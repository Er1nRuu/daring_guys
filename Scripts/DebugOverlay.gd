extends CanvasLayer
## Дебаг-оверлей: F3 — вкл/выкл. Показывает FPS, пинг, VRAM, draw calls.

# ─── UI ────────────────────────────────────────────────────────────
var _panel: PanelContainer
var _label: RichTextLabel  # было Label

# ─── Состояние ─────────────────────────────────────────────────────
var _visible_state := false
var _ping_ms := -1.0          # -1 = ещё не мерили, 0 = таймаут, >0 = мс
var _ping_in_progress := false
var _last_ping_at := 0.0
const PING_INTERVAL_SEC := 5.0

# ─── Lifecycle ─────────────────────────────────────────────────────
func _ready() -> void:
	visible = false
	_build_ui()

func _build_ui() -> void:
	_panel = PanelContainer.new()
	_panel.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_panel.position = Vector2(12, 12)
	_panel.size = Vector2(320, 260)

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

	# ← ЗАМЕНИЛ Label на RichTextLabel
	var label := RichTextLabel.new()
	label.bbcode_enabled = true
	label.fit_content = true
	label.add_theme_font_size_override("normal_font_size", 15)
	label.add_theme_color_override("default_color", Color(0.2, 1.0, 0.4))
	_panel.add_child(label)
	_label = label  # сохраняем ссылку
	add_child(_panel)

# ─── Ввод ──────────────────────────────────────────────────────────
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_F3:
			_toggle()
			get_viewport().set_input_as_handled()

func _toggle() -> void:
	_visible_state = not _visible_state
	visible = _visible_state
	if _visible_state:
		_start_ping_if_needed()

# ─── Основной цикл ─────────────────────────────────────────────────
var _ui_update_timer := 0.0

func _process(delta: float) -> void:
	if not _visible_state:
		return

	_ui_update_timer += delta
	if _ui_update_timer < 0.25:   # обновляем UI 4 раза в секунду
		return
	_ui_update_timer = 0.0

	# FPS
	var fps := Performance.get_monitor(Performance.TIME_FPS)

	# Время кадра (CPU) — сумма process + physics_process в мс
	var cpu_ms := (Performance.get_monitor(Performance.TIME_PROCESS)
				 + Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)) * 1000.0

	# GPU-метрики
	var vram_mb := Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0
	var objects := int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME))
	var draws := int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	var tris := int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))

	# Пинг
	var ping_str := "измеряется…" if _ping_in_progress else _format_ping(_ping_ms)

	# Цвет FPS: зелёный / жёлтый / красный
	var fps_color := Color(0.2, 1.0, 0.4) if fps >= 50 else (Color(1.0, 0.9, 0.2) if fps >= 30 else Color(1.0, 0.3, 0.3))

	_label.text = (
		"[ Debug — F3 toggle ]\n\n"
		+ "FPS:      [color=%s]%d[/color]\n" % [fps_color.to_html(), fps]
		+ "Frame:    %.2f ms (CPU)\n" % cpu_ms
		+ "Ping:     %s\n" % ping_str
		+ "VRAM:     %.1f MB\n" % vram_mb
		+ "Draws:    %d\n" % draws
		+ "Objects:  %d\n" % objects
		+ "Tris:     %d" % tris
	)

	# Периодический пинг
	if Time.get_ticks_msec() - _last_ping_at > PING_INTERVAL_SEC * 1000 and not _ping_in_progress:
		_start_ping_if_needed()

# ─── Пинг через UDP к 8.8.8.8:53 ───────────────────────────────────
func _start_ping_if_needed() -> void:
	if _ping_in_progress:
		return
	_ping_in_progress = true
	_ping_ms = -1.0
	_do_ping()

func _do_ping() -> void:
	var udp := PacketPeerUDP.new()
	if udp.connect_to_host("8.8.8.8", 53) != OK:
		_ping_ms = 0.0
		_ping_in_progress = false
		udp.close()
		return

	# Минимальный DNS-запрос (query root "." type A)
	var query := PackedByteArray([
		0x12, 0x34,  # transaction ID
		0x01, 0x00,  # flags: standard query
		0x00, 0x01,  # questions: 1
		0x00, 0x00, 0x00, 0x00, 0x00, 0x00,
		0x00,        # name: root label
		0x00, 0x01,  # type: A
		0x00, 0x01   # class: IN
	])
	udp.put_packet(query)

	var start := Time.get_ticks_msec()
	var timeout_ms := 2000
	var got := false

	# Ждём ответа неблокирующе
	for _i in range(timeout_ms / 16):
		await get_tree().process_frame
		if udp.get_available_packet_count() > 0:
			udp.get_packet()
			_ping_ms = float(Time.get_ticks_msec() - start)
			got = true
			break

	if not got:
		_ping_ms = 0.0   # таймаут

	_last_ping_at = Time.get_ticks_msec()
	_ping_in_progress = false
	udp.close()

func _format_ping(ms: float) -> String:
	if ms < 0:
		return "—"
	if ms == 0:
		return "timeout"
	var color := Color(0.2, 1.0, 0.4) if ms < 50 else (Color(1.0, 0.9, 0.2) if ms < 150 else Color(1.0, 0.3, 0.3))
	return "[color=%s]%.0f ms[/color]" % [color.to_html(), ms]
