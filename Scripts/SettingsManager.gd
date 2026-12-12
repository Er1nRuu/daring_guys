extends Node

var config = ConfigFile.new()
var config_path = "user://settings.cfg"

# Значения по умолчанию
var sensitivity := 0.002
var master_volume := 0.8
var fov := 75.0

func _ready() -> void:
	load_settings()

func load_settings() -> void:
	if config.load(config_path) == OK:
		sensitivity = config.get_value("input", "sensitivity", 0.002)
		master_volume = config.get_value("audio", "master", 0.8)
		fov = config.get_value("video", "fov", 75.0)
	else:
		print("Файл настроек не найден, используем значения по умолчанию")

func save_settings() -> void:
	config.set_value("input", "sensitivity", sensitivity)
	config.set_value("audio", "master", master_volume)
	config.set_value("video", "fov", fov)
	config.save(config_path)
	print("✅ Настройки сохранены")

# Применяем громкость ко всем аудио-шинам
func apply_audio() -> void:
	# 0 - это шина Master по умолчанию
	AudioServer.set_bus_volume_db(0, linear_to_db(master_volume))
