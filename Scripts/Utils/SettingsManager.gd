extends Node

signal settings_changed

const CONFIG_PATH := "user://settings.cfg"

var sensitivity: float = 0.0020
var master_volume: float = 0.8
var fov: float = 75.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	load_settings()
	apply_all()


func load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(CONFIG_PATH) != OK:
		return
	sensitivity = float(cfg.get_value("controls", "sensitivity", sensitivity))
	master_volume = float(cfg.get_value("audio", "master_volume", master_volume))
	fov = float(cfg.get_value("camera", "fov", fov))


func save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("controls", "sensitivity", sensitivity)
	cfg.set_value("audio", "master_volume", master_volume)
	cfg.set_value("camera", "fov", fov)
	cfg.save(CONFIG_PATH)


func apply_all() -> void:
	apply_audio()
	settings_changed.emit()


func apply_audio() -> void:
	var idx := AudioServer.get_bus_index("Master")
	if idx < 0:
		return
	var v: float = clampf(master_volume, 0.0, 1.0)
	AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(v, 0.0001)))
	AudioServer.set_bus_mute(idx, v <= 0.0001)
