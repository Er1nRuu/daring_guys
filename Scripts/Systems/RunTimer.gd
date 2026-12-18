extends Node

# Autoload "RunTimer" — ограничение времени забега.
# Если игрок не успевает эвакуироваться до конца таймера — он умирает,
# теряет весь лут и забег завершается экраном результатов.

signal tick(remaining: float, limit: float)
signal time_expired


var limit_sec: float = 0.0        # 0 = без ограничения
var elapsed: float = 0.0
var running: bool = false
var _hud: CanvasLayer = null
var _time_label: Label = null
var _flash_time: float = 0.0

const WARN_SEC := 60.0
const CRIT_SEC := 15.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


# Вызывается из WorldGenerator после спавна игрока
func start_run() -> void:
	limit_sec = RunData.effective_time_limit()
	elapsed = 0.0
	running = limit_sec > 0.0
	if running:
		_build_hud()
		print("[RunTimer] Лимит времени: %s" % _format(limit_sec))
	else:
		_hide_hud()
		print("[RunTimer] Ограничение по времени выключено")


func stop_run() -> void:
	running = false
	_hide_hud()


func remaining() -> float:
	if not running:
		return INF
	return maxf(0.0, limit_sec - elapsed)


func _process(delta: float) -> void:
	if not running:
		return
	# Не тикаем на паузе / в инвентаре (WorldEnvironment-сцены paused)
	var tree := get_tree()
	if tree.paused:
		return

	elapsed += delta
	var rem := remaining()
	_update_hud(rem)

	if rem <= 0.0:
		running = false
		time_expired.emit()
		_expire()


func _expire() -> void:
	var player := get_tree().get_first_node_in_group("player")
	if player == null or not player.has_method("die"):
		RunData.survived = false
		RunData.death_reason = "timeout"
		get_tree().change_scene_to_file("res://Scenes/Results.tscn")
		return
	# Смерть от нехватки времени: игрок теряет всё (лут не засчитывается)
	player.set("lost_everything", true)
	RunData.death_reason = "timeout"
	if player.has_method("notify"):
		player.notify("ВРЕМЯ ВЫШЛО! Вы теряете всё!", Color(1.0, 0.3, 0.2))
	player.die()


# ============================================================
# HUD ТАЙМЕРА
# ============================================================

func _build_hud() -> void:
	if _hud != null and is_instance_valid(_hud):
		_hud.visible = true
		return
	_hud = CanvasLayer.new()
	_hud.name = "RunTimerHUD"
	_hud.layer = 15

	_time_label = Label.new()
	_time_label.name = "TimeLabel"
	_time_label.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_time_label.offset_top = 14
	_time_label.offset_bottom = 58
	_time_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_time_label.add_theme_font_size_override("font_size", 30)
	_time_label.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	_time_label.add_theme_constant_override("outline_size", 6)
	_hud.add_child(_time_label)
	add_child(_hud)


func _hide_hud() -> void:
	if _hud != null and is_instance_valid(_hud):
		_hud.visible = false


func _update_hud(rem: float) -> void:
	if _time_label == null:
		return
	_time_label.text = "ДО КОНЦА РЕЙДА: %s" % _format(rem)

	var col := Color(0.85, 0.9, 0.8)
	if rem <= CRIT_SEC:
		col = Color(1.0, 0.25, 0.2)
		_flash_time += get_process_delta_time() * 8.0
		col.a = 0.6 + 0.4 * absf(sin(_flash_time))
	elif rem <= WARN_SEC:
		col = Color(1.0, 0.6, 0.2)
	_time_label.add_theme_color_override("font_color", col)


func _format(t: float) -> String:
	if is_inf(t):
		return "∞"
	var total := int(ceil(t))
	var m := total / 60
	var s := total % 60
	return "%02d:%02d" % [m, s]
