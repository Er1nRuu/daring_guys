extends CanvasLayer
class_name DeathSkullEffect

signal finished

var skull_texture_path: String = "res://Assets/skull.png"
@export var shader_path: String = "res://Shaders/death_skull.gdshader"

@export_group("Timing")
@export var open_duration: float = 0.18
@export var fly_duration: float = 0.52
@export var snap_duration: float = 0.08
@export var fade_duration: float = 0.28

var _skull: TextureRect
var _material: ShaderMaterial
var _flash: ColorRect

var _time: float = 0.0
var _playing: bool = false
var _viewport_size: Vector2 = Vector2(1920, 1080)


func _ready() -> void:
	layer = 100
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_ui()
	set_process(true)


func _build_ui() -> void:
	_flash = ColorRect.new()
	_flash.color = Color(0.35, 0.0, 0.0, 0.0)
	_flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flash.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_flash)

	_skull = TextureRect.new()
	_skull.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_skull.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_skull.custom_minimum_size = Vector2(512, 512)
	_skull.size = Vector2(512, 512)
	_skull.pivot_offset = Vector2(256, 256)
	_skull.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_skull.process_mode = Node.PROCESS_MODE_ALWAYS

	var shader := load(shader_path) as Shader
	if shader == null:
		push_error("[DeathSkullEffect] Шейдер не найден: " + shader_path)
		add_child(_skull)
		return

	var data := _load_skull_data()
	if data.is_empty():
		push_error("[DeathSkullEffect] Референс черепа не найден в проекте! Положи PNG как res://Textures/skull_ref.png")
		add_child(_skull)
		return

	_skull.texture = data["texture"]

	_material = ShaderMaterial.new()
	_material.shader = shader
	_material.set_shader_parameter("skull_tex", _skull.texture)
	_material.set_shader_parameter("split_y_left", data["split_left"])
	_material.set_shader_parameter("split_y_right", data["split_right"])
	_material.set_shader_parameter("open_amount", 0.02)
	_material.set_shader_parameter("shake_amount", 0.0)
	_material.set_shader_parameter("alpha", 0.0)
	_skull.material = _material
	add_child(_skull)


# =========================================================
# ПОИСК И ПОДГОТОВКА РЕФЕРЕНСА
# =========================================================

func _load_skull_data() -> Dictionary:
	var path := _find_skull_texture_path()
	if path == "":
		return {}

	print("[DeathSkullEffect] Референс найден: ", path)
	var tex := load(path) as Texture2D
	if tex == null:
		return {}

	var img := tex.get_image()
	if img == null:
		return {}
	if img.is_compressed():
		img.decompress()

	# Уменьшаем до 512 по большей стороне для быстрой обработки
	var w := img.get_width()
	var h := img.get_height()
	var scale := 512.0 / float(maxi(w, h))
	if scale < 1.0:
		img.resize(int(float(w) * scale), int(float(h) * scale), Image.INTERPOLATE_LANCZOS)

	# Обрезаем белые поля
	var bbox := _find_content_bbox(img)
	if bbox.size.x <= 2 or bbox.size.y <= 2:
		bbox = Rect2i(0, 0, img.get_width(), img.get_height())
	img = img.get_region(bbox)

	# Ищем диагональный разрез между черепом и челюстью
	var split := _detect_jaw_split(img)

	var final_tex := ImageTexture.create_from_image(img)
	return {
		"texture": final_tex,
		"split_left": split.x,
		"split_right": split.y,
	}


func _find_skull_texture_path() -> String:
	# 1. Прямые кандидаты
	var candidates := [
		skull_texture_path,
		"res://Textures/skull_ref.png",
		"res://textures/skull_ref.png",
		"res://Textures/Skull_ref.png",
		"res://Textures/skull.png",
		"res://textures/skull.png",
		"res://Textures/череп.png",
		"res://textures/череп.png",
	]
	for p in candidates:
		if p != "" and ResourceLoader.exists(p):
			return p

	# 2. Рекурсивный поиск по проекту
	return _scan_for_skull("res://")


func _scan_for_skull(root: String) -> String:
	var dir := DirAccess.open(root)
	if dir == null:
		return ""
	dir.list_dir_begin()
	var name := dir.get_next()
	while name != "":
		if name.begins_with("."):
			name = dir.get_next()
			continue
		var full := root.path_join(name)
		if dir.current_is_dir():
			if name != ".godot" and name != "addons":
				var res := _scan_for_skull(full)
				if res != "":
					dir.list_dir_end()
					return res
		else:
			var low := name.to_lower()
			if low.ends_with(".png") or low.ends_with(".jpg") or low.ends_with(".jpeg") or low.ends_with(".webp"):
				if low.contains("skull") or low.contains("череп") or low.contains("death_skull"):
					dir.list_dir_end()
					return full
		name = dir.get_next()
	dir.list_dir_end()
	return ""


func _find_content_bbox(img: Image) -> Rect2i:
	var w := img.get_width()
	var h := img.get_height()
	var bg := img.get_pixel(0, 0)

	var min_x := w
	var min_y := h
	var max_x := -1
	var max_y := -1

	for y in range(h):
		for x in range(w):
			var c := img.get_pixel(x, y)
			if c.a < 0.05:
				continue
			var min_ch := minf(c.r, minf(c.g, c.b))
			var bg_min := minf(bg.r, minf(bg.g, bg.b))
			if absf(min_ch - bg_min) > 0.06 or (c.a > 0.5 and (c.r < 0.9 or c.g < 0.9 or c.b < 0.9)):
				if x < min_x:
					min_x = x
				if y < min_y:
					min_y = y
				if x > max_x:
					max_x = x
				if y > max_y:
					max_y = y

	if max_x < min_x or max_y < min_y:
		return Rect2i(0, 0, w, h)

	return Rect2i(min_x, min_y, max_x - min_x + 1, max_y - min_y + 1)


func _detect_jaw_split(img: Image) -> Vector2:
	var w := img.get_width()
	var h := img.get_height()

	var points: Array[Vector2] = []
	var step_x: int = maxi(1, w / 16)
	for x in range(step_x, w - step_x, step_x):
		var best_run_start := -1
		var best_run_len := 0
		var cur_start := -1
		var cur_len := 0

		for y in range(int(float(h) * 0.25), int(float(h) * 0.85)):
			var c := img.get_pixel(x, y)
			var is_empty := c.a < 0.1 or minf(c.r, minf(c.g, c.b)) > 0.93
			if is_empty:
				if cur_start < 0:
					cur_start = y
					cur_len = 1
				else:
					cur_len += 1
				if cur_len > best_run_len:
					best_run_len = cur_len
					best_run_start = cur_start
			else:
				cur_start = -1
				cur_len = 0

		if best_run_len >= 3:
			var center_y := float(best_run_start) + float(best_run_len) * 0.5
			points.append(Vector2(float(x) / float(w), center_y / float(h)))

	if points.size() < 3:
		return Vector2(0.55, 0.55)

	var sum_x := 0.0
	var sum_y := 0.0
	var sum_xx := 0.0
	var sum_xy := 0.0
	var n := float(points.size())
	for p in points:
		sum_x += p.x
		sum_y += p.y
		sum_xx += p.x * p.x
		sum_xy += p.x * p.y

	var denom := n * sum_xx - sum_x * sum_x
	if absf(denom) < 0.0001:
		return Vector2(points[0].y, points[points.size() - 1].y)

	var a := (n * sum_xy - sum_x * sum_y) / denom
	var b := (sum_y - a * sum_x) / n

	var yl := clampf(b, 0.2, 0.8)
	var yr := clampf(a + b, 0.2, 0.8)
	return Vector2(yl, yr)


# =========================================================
# АНИМАЦИЯ
# =========================================================

func play_death_sequence() -> void:
	if _playing:
		return
	_playing = true
	_time = 0.0
	_viewport_size = get_viewport().get_visible_rect().size
	_skull.visible = true


func _process(delta: float) -> void:
	if not _playing:
		return
	if _material == null:
		return

	_time += delta
	_viewport_size = get_viewport().get_visible_rect().size

	var total := open_duration + fly_duration + snap_duration + fade_duration
	var t := _time

	var open_amount := 0.02
	var scale_val := 0.35
	var rot := deg_to_rad(-8.0)
	var screen_offset := Vector2(0.0, _viewport_size.y * 0.14)
	var shake := 0.2
	var alpha := 0.0
	var flash_alpha := 0.0

	if t < open_duration:
		var p := t / open_duration
		open_amount = lerpf(0.02, 0.22, p)
		scale_val = lerpf(0.35, 0.55, p)
		rot = deg_to_rad(lerpf(-14.0, -8.0, p))
		screen_offset = Vector2(0.0, _viewport_size.y * lerpf(0.20, 0.16, p))
		shake = lerpf(0.2, 0.45, p)
		alpha = clampf(p * 2.0, 0.0, 1.0)

	elif t < open_duration + fly_duration:
		var p := (t - open_duration) / fly_duration
		var pe := p * p * p
		open_amount = lerpf(0.22, 0.26, p) + sin(t * 40.0) * 0.008
		scale_val = lerpf(0.55, 5.2, pe)
		rot = deg_to_rad(lerpf(-8.0, 0.0, p))
		screen_offset = Vector2(sin(t * 55.0) * 10.0, lerpf(_viewport_size.y * 0.16, 0.0, p))
		shake = lerpf(0.45, 1.2, p)
		alpha = 1.0
		flash_alpha = lerpf(0.0, 0.35, p)

	elif t < open_duration + fly_duration + snap_duration:
		var p := (t - open_duration - fly_duration) / snap_duration
		open_amount = lerpf(0.26, -0.07, p)
		scale_val = lerpf(5.2, 5.8, p)
		rot = deg_to_rad(0.0)
		screen_offset = Vector2.ZERO
		shake = lerpf(1.2, 2.0, p)
		alpha = 1.0
		flash_alpha = lerpf(0.35, 0.88, p)

	else:
		var p := clampf((t - open_duration - fly_duration - snap_duration) / fade_duration, 0.0, 1.0)
		open_amount = -0.07
		scale_val = 5.8
		rot = 0.0
		screen_offset = Vector2.ZERO
		shake = lerpf(2.0, 0.0, p)
		alpha = 1.0 - p
		flash_alpha = lerpf(0.88, 1.0, p)

	_material.set_shader_parameter("open_amount", open_amount)
	_material.set_shader_parameter("shake_amount", shake)
	_material.set_shader_parameter("alpha", alpha)

	var center := _viewport_size * 0.5 + screen_offset
	_skull.position = center - _skull.size * 0.5
	_skull.scale = Vector2(scale_val, scale_val)
	_skull.rotation = rot

	_flash.color = Color(0.35, 0.0, 0.0, flash_alpha)

	if t >= total:
		_playing = false
		finished.emit()
