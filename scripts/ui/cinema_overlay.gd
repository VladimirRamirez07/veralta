class_name CinemaOverlay
extends Control
## Franjas negras de cine, fundido a negro (o blanco) y el aviso para saltar
## la cinematica. Tambien la tarjeta de titulo del final.

signal faded

const BAR_HEIGHT: float = 90.0

var _top: ColorRect
var _bottom: ColorRect
var _fade: ColorRect
var _hint: Label
var _title: Label
var _subtitle: Label
var _bars_tween: Tween
var _fade_tween: Tween


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_top = _bar()
	_top.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_bottom = _bar()
	_bottom.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_set_bars(0.0)
	_fade = ColorRect.new()
	_fade.color = Color(0, 0, 0, 0)
	_fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_fade)
	_hint = Label.new()
	_hint.text = "Esc: saltar"
	_hint.add_theme_font_size_override("font_size", 13)
	_hint.add_theme_color_override("font_color", Color(1, 1, 1, 0.55))
	_hint.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_hint.offset_left = -140.0
	_hint.offset_top = -56.0
	_hint.offset_right = -24.0
	_hint.offset_bottom = -30.0
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_hint.visible = false
	add_child(_hint)
	_title = _center_label(46, -40.0)
	_subtitle = _center_label(18, 22.0)


func _bar() -> ColorRect:
	var r := ColorRect.new()
	r.color = Color.BLACK
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(r)
	return r


func _center_label(font_size_px: int, offset: float) -> Label:
	var l := Label.new()
	l.set_anchors_preset(Control.PRESET_CENTER)
	l.offset_left = -500.0
	l.offset_right = 500.0
	l.offset_top = offset - 30.0
	l.offset_bottom = offset + 30.0
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", font_size_px)
	l.add_theme_color_override("font_color", Color(1.0, 0.97, 0.9))
	l.modulate.a = 0.0
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(l)
	return l


func _set_bars(t: float) -> void:
	_top.offset_bottom = BAR_HEIGHT * t
	_bottom.offset_top = -BAR_HEIGHT * t


func bars_shown() -> bool:
	return _top.offset_bottom > 1.0


## with_hint muestra "Esc: saltar" (en las conversaciones no hace falta).
func show_bars(on: bool, time: float = 0.5, with_hint: bool = true) -> void:
	_hint.visible = on and with_hint
	if _bars_tween and _bars_tween.is_valid():
		_bars_tween.kill()
	_bars_tween = create_tween()
	var from := _top.offset_bottom / BAR_HEIGHT
	_bars_tween.tween_method(_set_bars, from, 1.0 if on else 0.0, time)


## Fundido: alpha 1 cubre la pantalla, 0 la descubre.
func fade_to(alpha: float, time: float = 0.5, color: Color = Color.BLACK) -> void:
	if _fade_tween and _fade_tween.is_valid():
		_fade_tween.kill()
	_fade.color = Color(color, _fade.color.a)
	if time <= 0.0:
		_fade.color.a = alpha
		faded.emit()
		return
	_fade_tween = create_tween()
	_fade_tween.tween_property(_fade, "color:a", alpha, time)
	_fade_tween.tween_callback(func() -> void: faded.emit())


func fade_alpha() -> float:
	return _fade.color.a


func show_title(title: String, subtitle: String, time: float = 0.8) -> void:
	_title.text = title
	_subtitle.text = subtitle
	var tw := create_tween().set_parallel()
	tw.tween_property(_title, "modulate:a", 1.0 if title != "" else 0.0, time)
	tw.tween_property(_subtitle, "modulate:a", 1.0 if subtitle != "" else 0.0, time)


func hide_title(time: float = 0.6) -> void:
	var tw := create_tween().set_parallel()
	tw.tween_property(_title, "modulate:a", 0.0, time)
	tw.tween_property(_subtitle, "modulate:a", 0.0, time)


func title_text() -> String:
	return _title.text if _title.modulate.a > 0.05 else ""
