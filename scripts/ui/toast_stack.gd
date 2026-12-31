class_name ToastStack
extends Control
## Avisos cortos a la izquierda: misiones nuevas, objetivos cumplidos y
## objetos obtenidos. Se apilan y se desvanecen solos.

const PAPER := Color(1.0, 0.97, 0.9)
const HOLD: float = 3.2
const MAX_VISIBLE: int = 4

var _column: VBoxContainer
## Ultimos avisos (para las pruebas).
var history: Array[String] = []


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	offset_left = 24.0
	offset_top = 64.0
	offset_right = 420.0
	offset_bottom = 400.0
	_column = VBoxContainer.new()
	_column.set_anchors_preset(Control.PRESET_FULL_RECT)
	_column.add_theme_constant_override("separation", 6)
	_column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_column)


func push(title: String, detail: String = "", accent: Color = Color(1.0, 0.8, 0.42)) -> void:
	history.append(title + (": " + detail if detail != "" else ""))
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.1, 0.08, 0.06, 0.82)
	style.set_corner_radius_all(5)
	style.content_margin_left = 14
	style.content_margin_right = 14
	style.content_margin_top = 8
	style.content_margin_bottom = 8
	style.border_color = accent
	style.border_width_left = 3
	panel.add_theme_stylebox_override("panel", style)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 1)
	panel.add_child(box)
	var t := Label.new()
	t.text = tr(title)
	t.add_theme_font_size_override("font_size", 13)
	t.add_theme_color_override("font_color", accent)
	box.add_child(t)
	if detail != "":
		var d := Label.new()
		d.text = tr(detail)
		d.add_theme_font_size_override("font_size", 16)
		d.add_theme_color_override("font_color", PAPER)
		box.add_child(d)
	_column.add_child(panel)
	while _column.get_child_count() > MAX_VISIBLE:
		_column.get_child(0).free()
	panel.modulate.a = 0.0
	var tween := panel.create_tween()
	tween.tween_property(panel, "modulate:a", 1.0, 0.25)
	tween.tween_interval(HOLD)
	tween.tween_property(panel, "modulate:a", 0.0, 0.5)
	tween.tween_callback(panel.queue_free)
