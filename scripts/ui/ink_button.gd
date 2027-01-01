class_name InkButton
extends Button
## Boton de menu sin caja: texto en papel; al elegirlo (raton o teclado) se
## vuelve dorado, aparece una marca de tinta a la izquierda y una linea abajo.
## Puede llevar una segunda linea mas chica (detalle) debajo del texto.

var detail: String = "":
	set(value):
		detail = value
		_update_size()
		queue_redraw()
var font_size: int = 22
var align_center: bool = false

var _hover: float = 0.0


func _init(text_value: String = "", detail_value: String = "") -> void:
	text = text_value
	detail = detail_value
	flat = true
	focus_mode = Control.FOCUS_ALL
	alignment = HORIZONTAL_ALIGNMENT_LEFT
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for state in ["normal", "hover", "pressed", "focus", "disabled", "hover_pressed"]:
		add_theme_stylebox_override(state, StyleBoxEmpty.new())
	# El texto lo dibujamos nosotros, para el efecto de seleccion.
	add_theme_color_override("font_color", Color(0, 0, 0, 0))
	add_theme_color_override("font_hover_color", Color(0, 0, 0, 0))
	add_theme_color_override("font_pressed_color", Color(0, 0, 0, 0))
	add_theme_color_override("font_focus_color", Color(0, 0, 0, 0))
	add_theme_color_override("font_disabled_color", Color(0, 0, 0, 0))
	add_theme_color_override("font_hover_pressed_color", Color(0, 0, 0, 0))
	mouse_entered.connect(func() -> void: if not disabled: grab_focus())
	# Sonidos de la interfaz: un toque suave al pasar y un clic al elegir.
	focus_entered.connect(func() -> void: if is_visible_in_tree(): Game.sound().play_ui("ui_hover"))
	pressed.connect(func() -> void: Game.sound().play_ui("ui_confirm"))


func _ready() -> void:
	add_theme_font_size_override("font_size", font_size)
	_update_size()


func _update_size() -> void:
	custom_minimum_size = Vector2(0, font_size + 18 + (font_size * 0.62 + 4.0 if detail != "" else 0.0))


func _process(delta: float) -> void:
	var target := 1.0 if (has_focus() and not disabled) else 0.0
	if not is_equal_approx(_hover, target):
		_hover = move_toward(_hover, target, delta * 7.0)
		queue_redraw()


func _draw() -> void:
	var font := get_theme_font("font")
	var shown := tr(text)
	var base := UiKit.MUTED if disabled else UiKit.PAPER.lerp(UiKit.GOLD, _hover)
	var indent := 22.0 * _hover
	var text_size := font.get_string_size(shown, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
	var x := indent
	if align_center:
		x = (size.x - text_size.x) * 0.5
	var y := 8.0 + font.get_ascent(font_size)
	if _hover > 0.01 and not align_center:
		# Marca de tinta: un pequeno rombo dorado.
		var c := Vector2(6.0, y - font_size * 0.34)
		var r := 4.0 * _hover
		draw_colored_polygon(PackedVector2Array([c + Vector2(0, -r), c + Vector2(r, 0), c + Vector2(0, r), c + Vector2(-r, 0)]), Color(UiKit.GOLD, _hover))
	draw_string(font, Vector2(x, y), shown, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, base)
	if _hover > 0.01:
		var line_y := y + 5.0
		draw_line(Vector2(x, line_y), Vector2(x + text_size.x * _hover, line_y), Color(UiKit.GOLD, 0.7 * _hover), 1.5)
	if detail != "":
		var small := int(font_size * 0.62)
		draw_string(font, Vector2(x, y + small + 8.0), tr(detail), HORIZONTAL_ALIGNMENT_LEFT, size.x - x, small, Color(UiKit.PAPER, 0.5 if not disabled else 0.3))
