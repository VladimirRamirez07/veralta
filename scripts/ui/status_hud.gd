class_name StatusHud
extends Control
## Indicador abajo a la derecha: hora del dia con sol o luna, aceite de la
## linterna y un aviso cuando Lia esta dentro de la bruma.

const PAPER := Color(1.0, 0.97, 0.9)
const OIL_COLOR := Color(1.0, 0.74, 0.36)
const OIL_LOW := Color(0.92, 0.36, 0.28)
const MIST_COLOR := Color(0.7, 0.8, 1.0)

var day_night: DayNight
var lantern: Lantern
var spawner: ShadowSpawner
var player: Player

var _clock: Label
var _oil_bar: ProgressBar
var _oil_fill: StyleBoxFlat
var _oil_label: Label
var _mist_label: Label
var _icon: Control
var _stamina_bar: ProgressBar
var _stamina_fill: StyleBoxFlat
var _stamina_label: Label
const STAMINA_COLOR := Color(0.62, 0.86, 0.55)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	offset_left = -260.0
	offset_top = -168.0
	offset_right = -24.0
	offset_bottom = -20.0
	_build()


func clock_text() -> String:
	return _clock.text


func mist_warning_visible() -> bool:
	return _mist_label.visible


func _process(_delta: float) -> void:
	if day_night:
		_clock.text = day_night.clock_text()
		_icon.queue_redraw()
	if lantern:
		var ratio := lantern.oil / lantern.max_oil
		_oil_bar.value = ratio * 100.0
		_oil_fill.bg_color = OIL_LOW if ratio < 0.2 else OIL_COLOR
		_oil_label.text = "Linterna encendida" if lantern.is_on else "Linterna"
		_oil_label.add_theme_color_override("font_color", PAPER if lantern.is_on else Color(PAPER, 0.7))
	if spawner:
		_mist_label.visible = spawner.player_in_mist()
	if player:
		var show_stamina := player.stamina < player.max_stamina - 0.5 or player.is_climbing()
		_stamina_bar.visible = show_stamina
		_stamina_label.visible = show_stamina
		var r := player.stamina / player.max_stamina
		_stamina_bar.value = r * 100.0
		_stamina_fill.bg_color = OIL_LOW if r < 0.25 else STAMINA_COLOR


func stamina_visible() -> bool:
	return _stamina_bar.visible


func _build() -> void:
	var column := VBoxContainer.new()
	column.set_anchors_preset(Control.PRESET_FULL_RECT)
	column.alignment = BoxContainer.ALIGNMENT_END
	column.add_theme_constant_override("separation", 6)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(column)
	_mist_label = _label("En la bruma", 15, MIST_COLOR)
	_mist_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_mist_label.visible = false
	column.add_child(_mist_label)
	_stamina_label = _label("Resistencia", 13, Color(PAPER, 0.8))
	_stamina_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_stamina_label.visible = false
	column.add_child(_stamina_label)
	_stamina_bar = ProgressBar.new()
	_stamina_bar.show_percentage = false
	_stamina_bar.custom_minimum_size = Vector2(0, 6)
	_stamina_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sback := StyleBoxFlat.new()
	sback.bg_color = Color(0, 0, 0, 0.4)
	sback.set_corner_radius_all(3)
	_stamina_fill = StyleBoxFlat.new()
	_stamina_fill.bg_color = STAMINA_COLOR
	_stamina_fill.set_corner_radius_all(3)
	_stamina_bar.add_theme_stylebox_override("background", sback)
	_stamina_bar.add_theme_stylebox_override("fill", _stamina_fill)
	_stamina_bar.visible = false
	column.add_child(_stamina_bar)
	var clock_row := HBoxContainer.new()
	clock_row.alignment = BoxContainer.ALIGNMENT_END
	clock_row.add_theme_constant_override("separation", 8)
	clock_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(clock_row)
	_icon = Control.new()
	_icon.custom_minimum_size = Vector2(26, 26)
	_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_icon.draw.connect(_draw_icon)
	clock_row.add_child(_icon)
	_clock = _label("09:00", 24, PAPER)
	clock_row.add_child(_clock)
	_oil_label = _label("Linterna", 13, Color(PAPER, 0.7))
	_oil_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	column.add_child(_oil_label)
	_oil_bar = ProgressBar.new()
	_oil_bar.show_percentage = false
	_oil_bar.custom_minimum_size = Vector2(0, 8)
	_oil_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var back := StyleBoxFlat.new()
	back.bg_color = Color(0, 0, 0, 0.4)
	back.set_corner_radius_all(4)
	_oil_fill = StyleBoxFlat.new()
	_oil_fill.bg_color = OIL_COLOR
	_oil_fill.set_corner_radius_all(4)
	_oil_bar.add_theme_stylebox_override("background", back)
	_oil_bar.add_theme_stylebox_override("fill", _oil_fill)
	column.add_child(_oil_bar)


func _label(text: String, font_size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.5))
	l.add_theme_constant_override("shadow_offset_y", 1)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## Sol de dia, luna creciente de noche.
func _draw_icon() -> void:
	var c := _icon.size / 2.0
	if day_night == null or not day_night.is_night():
		_icon.draw_circle(c, 6.0, Color(1.0, 0.84, 0.45))
		for k in 8:
			var a := TAU * k / 8.0
			var dir := Vector2(cos(a), sin(a))
			_icon.draw_line(c + dir * 8.5, c + dir * 11.5, Color(1.0, 0.84, 0.45), 2.0, true)
	else:
		_icon.draw_circle(c, 8.0, Color(0.88, 0.9, 1.0))
		_icon.draw_circle(c + Vector2(4.0, -3.0), 7.0, Color(0.12, 0.14, 0.22))
