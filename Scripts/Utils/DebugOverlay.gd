extends CanvasLayer
## Дебаг-оверлей: F3 — вкл/выкл. F1 — сброс пика draw calls.

# ─── UI ────────────────────────────────────────────────────────────
var _panel: PanelContainer
var _label: RichTextLabel

# ─── Состояние ─────────────────────────────────────────────────────
var _visible_state := false
var _ping_ms := -1.0
var _ping_in_progress := false
var _last_ping_at := 0.0
const PING_INTERVAL_SEC := 5.0

var _max_draw_calls: int = 0
var _max_draw_calls_frame: int = 0

# Ссылка на спавнер
var _spawner: Node = null

# ─── Lifecycle ─────────────────────────────────────────────────────
func _ready() -> void:
	visible = false
	_build_ui()

func _build_ui() -> void:
	_panel = PanelContainer.new()
	_panel.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_panel.position = Vector2(12, 12)
	_panel.size = Vector2(340, 320)

	var style := StyleBoxFlat.new()
	style.bg_color = Color(0, 0, 0, 0.75)
	style.corner_radius_top_left = 6
	style.corner_radius_top_right = 6
	style.corner_radius_bottom_left = 6
	style.corner_radius_bottom_right = 6
	style.content_margin_left = 10
	style.content_margin_right = 10
	style.content_margin_top = 10
	style.content_margin_bottom = 10
	_panel.add_theme_stylebox_override("panel", style)

	var label := RichTextLabel.new()
	label.bbcode_enabled = true
	label.fit_content = true
	label.add_theme_font_size_override("normal_font_size", 15)
	label.add_theme_color_override("default_color", Color(0.2, 1.0, 0.4))
	_panel.add_child(label)
	_label = label
	add_child(_panel)

# ─── Ввод ──────────────────────────────────────────────────────────
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_F3:
			_toggle()
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_F1 and _visible_state:
			_max_draw_calls = 0
			_max_draw_calls_frame = 0
			get_viewport().set_input_as_handled()

func _toggle() -> void:
	_visible_state = not _visible_state
	visible = _visible_state
	if _visible_state:
		_start_ping_if_needed()

# ─── Основной цикл ─────────────────────────────────────────────────
var _ui_update_timer := 0.0

func _process(delta: float) -> void:
	if _visible_state:
		var current_draws := int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		if current_draws > _max_draw_calls:
			_max_draw_calls = current_draws
			_max_draw_calls_frame = Engine.get_frames_drawn()

	_ui_update_timer += delta
	if _ui_update_timer < 0.25: return
	_ui_update_timer = 0.0

	if not _visible_state: return

	# Пытаемся найти спавнер, если ещё не нашли
	if not is_instance_valid(_spawner):
		_spawner = get_tree().current_scene.find_child("MonsterSpawner", true, false)

	# FPS и системная инфа
	var fps := Performance.get_monitor(Performance.TIME_FPS)
	var cpu_ms := (Performance.get_monitor(Performance.TIME_PROCESS) + Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)) * 1000.0
	var vram_mb := Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0
	var objects := int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME))
	var draws := int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	var tris := int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))

	var ping_str := "измеряется…" if _ping_in_progress else _format_ping(_ping_ms)

	var fps_color := Color(0.2, 1.0, 0.4) if fps >= 50 else (Color(1.0, 0.9, 0.2) if fps >= 30 else Color(1.0, 0.3, 0.3))
	var draw_color_curr := _get_draw_color(draws)
	var draw_color_max := _get_draw_color(_max_draw_calls)

	var ui_text := "[ Debug — F3 toggle | F1 reset peak ]\n\n"
	ui_text += "FPS:       [color=%s]%d[/color]\n" % [fps_color.to_html(), fps]
	ui_text += "Frame:     %.2f ms (CPU)\n" % cpu_ms
	ui_text += "Ping:      %s\n" % ping_str
	ui_text += "VRAM:      %.1f MB\n" % vram_mb
	ui_text += "Draws:     [color=%s]%d[/color]\n" % [draw_color_curr.to_html(), draws]
	ui_text += "Max Draws: [color=%s]%d[/color] (кадр %d)\n" % [draw_color_max.to_html(), _max_draw_calls, _max_draw_calls_frame]
	ui_text += "Objects:   %d\n" % objects
	ui_text += "Tris:      %d\n" % tris
	ui_text += "---------------------------\n"

	# Читаем данные напрямую из скрипта спавнера
	if is_instance_valid(_spawner):
		var threat = _spawner.get("_current_threat") if "_current_threat" in _spawner else 0.0
		var elapsed = _spawner.get("_elapsed_time") if "_elapsed_time" in _spawner else 0.0
		var max_cap = _spawner.get("max_threat_cap") if "max_threat_cap" in _spawner else 100.0
		var alive = _spawner.get("_alive_count") if "_alive_count" in _spawner else 0
		
		var threat_ratio = threat / max_cap if max_cap > 0 else 0
		var threat_color := Color(0.2, 1.0, 0.4) if threat_ratio < 0.3 else (Color(1.0, 0.9, 0.2) if threat_ratio < 0.7 else Color(1.0, 0.3, 0.3))

		ui_text += "Time:      %.0f сек\n" % elapsed
		ui_text += "Threat:    [color=%s]%.1f / %.1f[/color]\n" % [threat_color.to_html(), threat, max_cap]
		ui_text += "Monsters:  %d\n" % alive
	else:
		ui_text += "[color=red]MonsterSpawner не найден![/color]\n"

	_label.text = ui_text

	if Time.get_ticks_msec() - _last_ping_at > PING_INTERVAL_SEC * 1000 and not _ping_in_progress:
		_start_ping_if_needed()

func _get_draw_color(calls: int) -> Color:
	if calls < 500: return Color(0.2, 1.0, 0.4)
	elif calls < 1500: return Color(1.0, 0.9, 0.2)
	else: return Color(1.0, 0.3, 0.3)

# ─── Пинг ───
func _start_ping_if_needed() -> void:
	if _ping_in_progress: return
	_ping_in_progress = true
	_ping_ms = -1.0
	_do_ping()

func _do_ping() -> void:
	var udp := PacketPeerUDP.new()
	if udp.connect_to_host("8.8.8.8", 53) != OK:
		_ping_ms = 0.0; _ping_in_progress = false; udp.close(); return
	udp.put_packet(PackedByteArray([0x12, 0x34, 0x01, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x01, 0x00, 0x01]))
	var start := Time.get_ticks_msec()
	for _i in range(float(2000) / float(16)):
		await get_tree().process_frame
		if udp.get_available_packet_count() > 0:
			udp.get_packet(); _ping_ms = float(Time.get_ticks_msec() - start); break
	_last_ping_at = Time.get_ticks_msec()
	_ping_in_progress = false
	udp.close()

func _format_ping(ms: float) -> String:
	if ms < 0: return "—"
	if ms == 0: return "timeout"
	var color := Color(0.2, 1.0, 0.4) if ms < 50 else (Color(1.0, 0.9, 0.2) if ms < 150 else Color(1.0, 0.3, 0.3))
	return "[color=%s]%.0f ms[/color]" % [color.to_html(), ms]
