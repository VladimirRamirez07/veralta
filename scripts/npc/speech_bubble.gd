class_name SpeechBubble
extends Label3D
## Burbuja de texto sobre la cabeza de un personaje: aparece, se queda unos
## segundos y se desvanece. Siempre mira a la camara y solo se ve de cerca.

const FADE_IN: float = 0.2
const FADE_OUT: float = 0.45

var _time_left: float = 0.0
var _alpha: float = 0.0


func _init() -> void:
	billboard = BaseMaterial3D.BILLBOARD_ENABLED
	font_size = 44
	outline_size = 12
	pixel_size = 0.0042
	modulate = Color(1.0, 0.98, 0.92, 0.0)
	outline_modulate = Color(0.12, 0.09, 0.07, 0.0)
	autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	width = 820.0
	horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	visibility_range_end = 26.0
	visibility_range_end_margin = 4.0
	visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	visible = false


## Muestra un texto (se traduce) por duration segundos.
func say(new_text: String, duration: float = 3.0) -> void:
	text = tr(new_text)
	_time_left = duration
	visible = true


func is_showing() -> bool:
	return visible and _time_left > 0.0


func _process(delta: float) -> void:
	if not visible:
		return
	_time_left -= delta
	if _time_left > 0.0:
		_alpha = minf(_alpha + delta / FADE_IN, 1.0)
	else:
		_alpha -= delta / FADE_OUT
		if _alpha <= 0.0:
			_alpha = 0.0
			visible = false
	modulate.a = _alpha
	outline_modulate.a = _alpha * 0.85
