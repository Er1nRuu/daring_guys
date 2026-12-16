extends Node

signal slot_selected(slot_index: int, payload: Dictionary)

@export var title_label_path: NodePath
@export var value_label_path: NodePath
@export var icon_rect_path: NodePath

var slot_index: int = -1
var payload: Dictionary = {}

var _button: BaseButton
var _title_lbl: Label
var _value_lbl: Label
var _icon_rect: ColorRect

func _ready() -> void:
	_cache_nodes()
	_connect_button()

func _cache_nodes() -> void:
	var self_node: Node = self
	if self_node is BaseButton:
		_button = self_node as BaseButton
	else:
		var btns: Array[Node] = find_children("*", "BaseButton", true, false)
		if btns.size() > 0:
			_button = btns[0] as BaseButton

	_title_lbl = _find_label(title_label_path, ["title", "name"])
	_value_lbl = _find_label(value_label_path, ["value", "price", "subtitle", "count"])
	_icon_rect = _find_rect(icon_rect_path, ["icon", "color"])

func _connect_button() -> void:
	if _button != null and not _button.pressed.is_connected(_on_pressed):
		_button.pressed.connect(_on_pressed)

func _find_label(path: NodePath, hints: Array[String]) -> Label:
	if not path.is_empty():
		var n: Node = get_node_or_null(path)
		if n is Label:
			return n as Label
	var labels: Array[Node] = find_children("*", "Label", true, false)
	for c: Node in labels:
		var nl: String = String(c.name).to_lower()
		for h: String in hints:
			if nl.contains(h):
				return c as Label
	if labels.size() > 0:
		return labels[0] as Label
	return null

func _find_rect(path: NodePath, hints: Array[String]) -> ColorRect:
	if not path.is_empty():
		var n: Node = get_node_or_null(path)
		if n is ColorRect:
			return n as ColorRect
	for c: Node in find_children("*", "ColorRect", true, false):
		var nl: String = String(c.name).to_lower()
		for h: String in hints:
			if nl.contains(h):
				return c as ColorRect
	return null

func setup(data: Dictionary, index: int) -> void:
	slot_index = index
	payload = data

	_cache_nodes()
	_connect_button()

	var title_text: String = "Пусто"
	var raw_title: Variant = data.get("title", "Пусто")
	if raw_title != null:
		title_text = String(raw_title)

	var sub_text: String = ""
	var raw_sub: Variant = data.get("subtitle", "")
	if raw_sub != null:
		sub_text = String(raw_sub)

	var col: Color = Color(0.8, 0.8, 0.8)
	var raw_col: Variant = data.get("color", Color(0.8, 0.8, 0.8))
	if raw_col is Color:
		col = raw_col as Color

	if _title_lbl != null:
		_title_lbl.text = title_text
		_title_lbl.modulate = col
	if _value_lbl != null:
		_value_lbl.text = sub_text
	if _icon_rect != null:
		_icon_rect.color = col

func _on_pressed() -> void:
	slot_selected.emit(slot_index, payload)
