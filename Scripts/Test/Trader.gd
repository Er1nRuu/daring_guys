class_name Trader
extends Area3D

var _ui: CanvasLayer
var _panel: PanelContainer
var _label: RichTextLabel
var _visible_state: bool = false


func _ready() -> void:
	add_to_group("trader")
	_ensure_visuals()
	_ensure_crate()
	_build_ui()


func _ensure_crate() -> void:
	if get_node_or_null("DepositCrate") != null:
		return
	var crate := LootContainer.new()
	crate.name = "DepositCrate"
	crate.container_name = "Ящик продажи"
	crate.is_portable = false
	crate.capacity_weight = 500.0
	crate.max_items = 128
	add_child(crate)
	crate.position = Vector3(2.8, 0.0, 0.0)


func _ensure_visuals() -> void:
	if get_node_or_null("Mesh") == null:
		var mesh := MeshInstance3D.new()
		mesh.name = "Mesh"
		var box := BoxMesh.new()
		box.size = Vector3(1.2, 2.0, 0.8)
		mesh.mesh = box
		mesh.position.y = 1.0
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.3, 0.5, 0.2)
		mesh.material_override = mat
		add_child(mesh)

	if get_node_or_null("Col") == null:
		var col := CollisionShape3D.new()
		col.name = "Col"
		var shape := BoxShape3D.new()
		shape.size = Vector3(1.5, 2.0, 1.2)
		col.shape = shape
		col.position.y = 1.0
		add_child(col)

	if get_node_or_null("Label") == null:
		var label := Label3D.new()
		label.name = "Label"
		label.position = Vector3(0, 2.3, 0)
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.font_size = 28
		label.text = "Торговец\n[E] сдать рюкзак"
		add_child(label)


func _build_ui() -> void:
	_ui = CanvasLayer.new()
	_ui.layer = 40
	_ui.visible = false
	add_child(_ui)

	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ui.add_child(root)

	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.45)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(center)

	_panel = PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.05, 0.05, 0.05, 0.95)
	style.corner_radius_top_left = 10
	style.corner_radius_top_right = 10
	style.corner_radius_bottom_left = 10
	style.corner_radius_bottom_right = 10
	style.border_color = Color(1.0, 0.85, 0.3, 0.5)
	style.border_width_left = 1
	style.border_width_right = 1
	style.border_width_top = 1
	style.border_width_bottom = 1
	style.content_margin_left = 28
	style.content_margin_right = 28
	style.content_margin_top = 24
	style.content_margin_bottom = 24
	_panel.add_theme_stylebox_override("panel", style)
	center.add_child(_panel)

	_label = RichTextLabel.new()
	_label.bbcode_enabled = true
	_label.fit_content = true
	_label.scroll_active = false
	_label.custom_minimum_size = Vector2(560, 0)
	_label.add_theme_font_size_override("normal_font_size", 20)
	_label.add_theme_color_override("default_color", Color(0.95, 0.95, 0.95))
	_panel.add_child(_label)


func is_ui_open() -> bool:
	return _visible_state


func sell(container: LootContainer) -> void:
	if container == null or not is_instance_valid(container):
		return

	var agg: Dictionary = {}
	for item in container.items:
		var nm: String = str(item.get("name", "?"))
		var val: int = int(item.get("value", 0))
		if not agg.has(nm):
			agg[nm] = {"count": 0, "total": 0}
		agg[nm]["count"] += 1
		agg[nm]["total"] += val

	var total_sum: int = container.get_total_value()
	var count_items: int = container.items.size()

	container.items.clear()
	container.current_weight = 0.0
	container._update_label()

	_show_result(agg, total_sum, count_items)


func _show_result(agg: Dictionary, total_sum: int, count_items: int) -> void:
	if count_items == 0:
		_label.text = "[center]Торговец смотрит на пустой рюкзак...[/center]\n\n[center][color=#aaaaaa][E / Esc] закрыть[/color][/center]"
	else:
		var text := "[center][font_size=24]Торговец оценил хабар:[/font_size][/center]\n\n"
		for nm in agg.keys():
			var info: Dictionary = agg[nm]
			text += "  %s  x%d  —  $%d\n" % [nm, info["count"], info["total"]]
		text += "\n[center][font_size=24]Итого: [color=#ffd700]$%d[/color][/font_size][/center]" % total_sum
		text += "\n[center][color=#aaaaaa][E / Esc] закрыть[/color][/center]"
		_label.text = text

	_ui.visible = true
	_visible_state = true


func _unhandled_input(event: InputEvent) -> void:
	if not _visible_state:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_E or event.keycode == KEY_ESCAPE:
			_ui.visible = false
			_visible_state = false
			get_viewport().set_input_as_handled()
