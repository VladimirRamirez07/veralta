class_name OptionRow
extends Button
## Una fila de opciones: nombre a la izquierda y valor a la derecha. Con
## valores fijos (Español / English, Sí / No) el clic o Enter pasa al
## siguiente; con un rango (volumen, sensibilidad) se dibuja una barra.
## Izquierda y derecha cambian el valor en los dos casos.

signal value_changed(value: Variant)

var title: String = ""
## Valores fijos y sus nombres. Vacio si es un rango.
var values: Array = []
var names: Array = []
var index: int = 0
## Rango numerico.
var min_value: float = 0.0
var max_value: float = 1.0
var step_value: float = 0.1
var number: float = 0.0
var percent: bool = true

var _hover: float = 0.0


static func choice(row_title: String, row_values: Array, row_names: Array, current: Variant) -> OptionRow:
	var r := OptionRow.new()
	r.title = row_title
	r.values = row_values
	r.names = row_names
	r.index = maxi(row_values.find(current), 0)
	return r


static func slider(row_title: String, lo: float, hi: float, step: float, current: float, show_percent: bool = true) -> OptionRow:
	var r := OptionRow.new()
	r.title = row_title
	r.min_value = lo
	r.max_value = hi
	r.step_value = step
	r.number = clampf(current, lo, hi)
	r.percent = show_percent
	return r


func _init() -> void:
	flat = true
	focus_mode = Control.FOCUS_ALL
	custom_minimum_size = Vector2(0, 40)
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for state in ["normal", "hover", "pressed", "focus", "disabled", "hover_pressed"]:
		add_theme_stylebox_override(state, StyleBoxEmpty.new())
	mouse_entered.connect(grab_focus)
	pressed.connect(func() -> void:
		if is_slider():
			return
		change(1))


func is_slider() -> bool:
	return values.is_empty()


func value() -> Variant:
	return number if is_slider() else values[index]


func change(direction: int) -> void:
	if is_slider():
		var before := number
		number = clampf(snappedf(number + direction * step_value, step_value), min_value, max_value)
		if is_equal_approx(before, number):
			return
	else:
		index = posmod(index + direction, values.size())
	queue_redraw()
	value_changed.emit(value())


func _gui_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_right"):
		change(1)
		accept_event()
	elif event.is_action_pressed("ui_left"):
		change(-1)
		accept_event()
	elif is_slider() and event is InputEventMouseButton and (event as InputEventMouseButton).pressed and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		var bar := _bar_rect()
		var x := (event as InputEventMouseButton).position.x
		if x >= bar.position.x - 6.0:
			var t := clampf((x - bar.position.x) / bar.size.x, 0.0, 1.0)
			number = clampf(snappedf(lerpf(min_value, max_value, t), step_value), min_value, max_value)
			queue_redraw()
			value_changed.emit(value())
			accept_event()


func _process(delta: float) -> void:
	var target := 1.0 if has_focus() else 0.0
	if not is_equal_approx(_hover, target):
		_hover = move_toward(_hover, target, delta * 7.0)
		queue_redraw()


func _bar_rect() -> Rect2:
	return Rect2(size.x * 0.62, size.y * 0.5 - 3.0, size.x * 0.38 - 56.0, 6.0)


func _draw() -> void:
	var font := get_theme_font("font")
	var fs := 18
	var y := size.y * 0.5 + font.get_ascent(fs) * 0.36
	if _hover > 0.01:
		draw_rect(Rect2(0, 2, size.x, size.y - 4), Color(UiKit.PAPER, 0.05 * _hover))
		draw_rect(Rect2(0, 2, 2.0, size.y - 4), Color(UiKit.GOLD, _hover))
	var color := UiKit.PAPER.lerp(UiKit.GOLD, _hover)
	draw_string(font, Vector2(14, y), tr(title), HORIZONTAL_ALIGNMENT_LEFT, size.x * 0.6 - 14.0, fs, color)
	if is_slider():
		var bar := _bar_rect()
		var t := inverse_lerp(min_value, max_value, number)
		draw_rect(bar, Color(UiKit.PAPER, 0.15))
		draw_rect(Rect2(bar.position, Vector2(bar.size.x * t, bar.size.y)), Color(UiKit.GOLD, 0.6 + 0.4 * _hover))
		var knob := Vector2(bar.position.x + bar.size.x * t, bar.position.y + bar.size.y * 0.5)
		draw_circle(knob, 6.0, UiKit.PAPER.lerp(UiKit.GOLD, _hover))
		var shown := ("%d%%" % roundi(number * 100.0)) if percent else ("%.2fx" % number)
		draw_string(font, Vector2(size.x - 48.0, y), shown, HORIZONTAL_ALIGNMENT_RIGHT, 44.0, 15, Color(UiKit.PAPER, 0.7))
	else:
		var shown := tr(str(names[index]))
		var w := font.get_string_size(shown, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var right := size.x - 14.0
		draw_string(font, Vector2(right - w - 18.0, y), shown, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, color)
		# Flechas a los lados del valor.
		var arrow := Color(UiKit.PAPER, 0.35 + 0.5 * _hover)
		var cy := size.y * 0.5
		var lx := right - w - 32.0
		draw_colored_polygon(PackedVector2Array([Vector2(lx, cy), Vector2(lx + 6, cy - 5), Vector2(lx + 6, cy + 5)]), arrow)
		var rx := right - 4.0
		draw_colored_polygon(PackedVector2Array([Vector2(rx, cy), Vector2(rx - 6, cy - 5), Vector2(rx - 6, cy + 5)]), arrow)
