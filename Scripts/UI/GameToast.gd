extends CanvasLayer
class_name GameToast

## Консольные уведомления в правом верхнем углу.
## Новые появляются сверху, старые смещаются вниз и быстро исчезают.

const MARGIN_RIGHT := 16.0
const MARGIN_TOP := 16.0
const SHOW_TIME := 1.4
const FADE_TIME := 0.25
const MAX_VISIBLE := 6

var _root: Control
var _vbox: VBoxContainer


func _ready() -> void:
	layer = 60
	process_mode = Node.PROCESS_MODE_ALWAYS

	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	_vbox = VBoxContainer.new()
	_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vbox.add_theme_constant_override("separation", 4)
	_root.add_child(_vbox)

	# Правый верхний угол
	_vbox.anchor_left = 1.0
	_vbox.anchor_right = 1.0
	_vbox.anchor_top = 0.0
	_vbox.anchor_bottom = 0.0
	_vbox.offset_left = -480.0 - MARGIN_RIGHT
	_vbox.offset_right = -MARGIN_RIGHT
	_vbox.offset_top = MARGIN_TOP
	_vbox.offset_bottom = MARGIN_TOP + 320.0
	_vbox.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_vbox.grow_vertical = Control.GROW_DIRECTION_END


func push(text: String, _accent: Color = Color(0.3, 1.0, 0.35)) -> void:
	_spawn_line(text)


func push_sale(lines: Array[String], total: int) -> void:
	for i in range(mini(lines.size(), 5)):
		_spawn_line(lines[i])
	if lines.size() > 5:
		_spawn_line("...и ещё %d" % (lines.size() - 5))
	_spawn_line("Итого: $%d" % total)


func _spawn_line(text: String) -> void:
	while _vbox.get_child_count() >= MAX_VISIBLE:
		var oldest: Node = _vbox.get_child(_vbox.get_child_count() - 1)
		_vbox.remove_child(oldest)
		oldest.queue_free()

	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", 15)
	label.add_theme_color_override("font_color", Color(0.25, 1.0, 0.35))
	label.modulate.a = 0.0

	_vbox.add_child(label)
	_vbox.move_child(label, 0)

	var tw_in := create_tween()
	tw_in.tween_property(label, "modulate:a", 1.0, FADE_TIME)
	await tw_in.finished

	await get_tree().create_timer(SHOW_TIME).timeout

	if not is_instance_valid(label):
		return

	var tw_out := create_tween()
	tw_out.tween_property(label, "modulate:a", 0.0, FADE_TIME)
	await tw_out.finished

	if is_instance_valid(label):
		label.queue_free()
