class_name DialogueBox
extends Control
## Cuadro de dialogo abajo al centro: nombre de quien habla con su color,
## retrato con su inicial, texto que aparece letra por letra y opciones de
## respuesta. E, Espacio o clic avanzan (y completan la linea si todavia se
## esta escribiendo). Las opciones se eligen con clic, con 1 y 2, o con
## arriba/abajo y E.

signal started
## Se muestra una linea nueva (con el nombre de quien habla, sin traducir).
signal line_shown(speaker: String)
signal finished
signal choice_made(index: int)

const CHARS_PER_SECOND: float = 48.0
const PANEL_COLOR := Color(0.12, 0.095, 0.075, 0.94)
const PAPER := Color(1.0, 0.96, 0.88)

const CHARACTER_COLORS := {
	"Lía": Color(0.86, 0.58, 0.3),
	"Marisol": Color(0.85, 0.42, 0.5),
	"Beto": Color(0.38, 0.66, 0.86),
	"Capitana Rosa": Color(0.78, 0.3, 0.26),
	"Ulises": Color(0.56, 0.62, 0.7),
	"Kiko": Color(0.45, 0.85, 0.85),
}
const DEFAULT_COLOR := Color(0.7, 0.66, 0.58)

var is_active: bool = false
var lines_shown: int = 0

var _queue: Array = []
var _convo: Dictionary = {}
var _choices_shown: bool = false
var _choice_index: int = 0
var _choice_buttons: Array[Button] = []
var _typing: bool = false
var _visible_chars: float = 0.0
var _opened_frame: int = -1

var _panel: PanelContainer
var _name_label: Label
var _portrait: Control
var _portrait_letter: Label
var _text: Label
var _choices_box: VBoxContainer
var _hint: Label
var _speaker_color := DEFAULT_COLOR


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	_build()


## Empieza una conversacion (un diccionario de DialogueLibrary.pick).
func start(convo: Dictionary) -> void:
	if convo.is_empty():
		return
	_convo = convo
	_queue = (convo.get("lines", []) as Array).duplicate()
	_choices_shown = false
	lines_shown = 0
	is_active = true
	visible = true
	_opened_frame = Engine.get_process_frames()
	Game.state().ui_busy = true
	started.emit()
	_next()


func current_text() -> String:
	return _text.text


func visible_text() -> String:
	return _text.text.substr(0, _text.visible_characters) if _text.visible_characters >= 0 else _text.text


func current_speaker() -> String:
	return _name_label.text


func is_typing() -> bool:
	return _typing


func choices_visible() -> bool:
	return _choices_shown


## Avanza: completa la linea si se esta escribiendo, o pasa a la siguiente.
func advance() -> void:
	if not is_active or _choices_shown:
		return
	if _typing:
		_finish_typing()
	else:
		_next()


func choose(index: int) -> void:
	if not _choices_shown:
		return
	var choices: Array = _convo.get("choices", [])
	if index < 0 or index >= choices.size():
		return
	var choice: Dictionary = choices[index]
	if choice.has("set_flag"):
		Game.state().set_flag(choice.set_flag)
	_choices_shown = false
	_clear_choices()
	_queue = (choice.get("lines", []) as Array).duplicate()
	if choice.get("again", false):
		# Temas de charla: despues de contestar se vuelve al menu, sin el tema
		# que ya se eligio.
		var rest := choices.duplicate()
		rest.remove_at(index)
		_convo["choices"] = rest
		_convo.erase("_chosen")
	else:
		_queue.append_array(_convo.get("after", []))
	choice_made.emit(index)
	_next()


func _next() -> void:
	if _queue.is_empty():
		var choices: Array = _convo.get("choices", [])
		if not choices.is_empty() and not _convo.has("_chosen"):
			_convo["_chosen"] = true
			_show_choices(choices)
		else:
			_end()
		return
	var line: Array = _queue.pop_front()
	_show_line(str(line[0]), str(line[1]))


func _show_line(speaker: String, text: String) -> void:
	lines_shown += 1
	line_shown.emit(speaker)
	_speaker_color = CHARACTER_COLORS.get(speaker, DEFAULT_COLOR)
	# Los dialogos se escriben en espanol; aca se traducen al idioma elegido.
	var shown_name := tr(speaker)
	_name_label.text = shown_name
	_name_label.add_theme_color_override("font_color", _speaker_color)
	_portrait_letter.text = shown_name.substr(0, 1)
	_portrait.queue_redraw()
	_text.text = tr(text)
	_visible_chars = 0.0
	_text.visible_characters = 0
	_typing = true
	_hint.visible = false


func _finish_typing() -> void:
	_typing = false
	_text.visible_characters = -1
	_hint.visible = true


## Termina la conversacion de golpe (al saltar una cinematica).
func force_end() -> void:
	if is_active:
		_end()


func _end() -> void:
	if _convo.has("set_flag"):
		Game.state().set_flag(_convo.set_flag)
	_convo.erase("_chosen")
	is_active = false
	visible = false
	Game.state().ui_busy = false
	finished.emit()


func _process(delta: float) -> void:
	if not _typing:
		return
	_visible_chars += CHARS_PER_SECOND * delta
	_text.visible_characters = int(_visible_chars)
	if _visible_chars >= _text.text.length():
		_finish_typing()


func _unhandled_input(event: InputEvent) -> void:
	if not is_active:
		return
	# La misma pulsacion que abrio el dialogo no lo hace avanzar.
	if Engine.get_process_frames() == _opened_frame:
		return
	if _choices_shown:
		if event.is_action_pressed("move_forward"):
			_select_choice(_choice_index - 1)
		elif event.is_action_pressed("move_back"):
			_select_choice(_choice_index + 1)
		elif event.is_action_pressed("interact") or event.is_action_pressed("jump"):
			choose(_choice_index)
		elif event is InputEventKey and event.pressed and not event.echo:
			var key := (event as InputEventKey).physical_keycode
			if key >= KEY_1 and key <= KEY_9:
				choose(key - KEY_1)
	elif event.is_action_pressed("interact") or event.is_action_pressed("jump") or (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
		advance()
	get_viewport().set_input_as_handled()


func _show_choices(choices: Array) -> void:
	_choices_shown = true
	_clear_choices()
	for k in choices.size():
		var b := Button.new()
		b.text = "%d.  %s" % [k + 1, tr(choices[k].text)]
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_size_override("font_size", 16)
		_style_choice(b, false)
		var idx := k
		b.pressed.connect(func() -> void: choose(idx))
		b.mouse_entered.connect(func() -> void: _select_choice(idx))
		_choices_box.add_child(b)
		_choice_buttons.append(b)
	_select_choice(0)
	_hint.visible = false


func _select_choice(index: int) -> void:
	if _choice_buttons.is_empty():
		return
	_choice_index = clampi(index, 0, _choice_buttons.size() - 1)
	for k in _choice_buttons.size():
		_style_choice(_choice_buttons[k], k == _choice_index)


func _style_choice(b: Button, selected: bool) -> void:
	var box := StyleBoxFlat.new()
	box.bg_color = Color(PAPER, 0.14) if selected else Color(0, 0, 0, 0)
	box.set_corner_radius_all(4)
	box.content_margin_left = 12
	box.content_margin_right = 12
	box.content_margin_top = 6
	box.content_margin_bottom = 6
	box.border_color = Color(_speaker_color, 0.9) if selected else Color(0, 0, 0, 0)
	box.border_width_left = 3
	for state in ["normal", "hover", "pressed", "focus"]:
		b.add_theme_stylebox_override(state, box)
	var color := PAPER if selected else Color(PAPER, 0.7)
	b.add_theme_color_override("font_color", color)
	b.add_theme_color_override("font_hover_color", PAPER)


func _clear_choices() -> void:
	for b in _choice_buttons:
		b.queue_free()
	_choice_buttons.clear()


func _build() -> void:
	var bottom := MarginContainer.new()
	bottom.set_anchors_preset(Control.PRESET_FULL_RECT)
	bottom.add_theme_constant_override("margin_bottom", 64)
	bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bottom)
	var anchor_box := VBoxContainer.new()
	anchor_box.alignment = BoxContainer.ALIGNMENT_END
	anchor_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom.add_child(anchor_box)
	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	anchor_box.add_child(center)
	_panel = PanelContainer.new()
	_panel.custom_minimum_size = Vector2(780, 0)
	var style := StyleBoxFlat.new()
	style.bg_color = PANEL_COLOR
	style.set_corner_radius_all(8)
	style.set_content_margin_all(18)
	style.shadow_color = Color(0, 0, 0, 0.4)
	style.shadow_size = 14
	style.border_color = Color(1, 1, 1, 0.06)
	style.set_border_width_all(1)
	_panel.add_theme_stylebox_override("panel", style)
	center.add_child(_panel)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	_panel.add_child(row)
	_portrait = Control.new()
	_portrait.custom_minimum_size = Vector2(64, 64)
	_portrait.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_portrait.draw.connect(func() -> void:
		var c := _portrait.size / 2.0
		_portrait.draw_circle(c, 32.0, Color(_speaker_color, 0.22))
		_portrait.draw_arc(c, 31.0, 0.0, TAU, 32, _speaker_color, 2.0, true))
	row.add_child(_portrait)
	_portrait_letter = Label.new()
	_portrait_letter.set_anchors_preset(Control.PRESET_FULL_RECT)
	_portrait_letter.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_portrait_letter.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_portrait_letter.add_theme_font_size_override("font_size", 28)
	_portrait_letter.add_theme_color_override("font_color", PAPER)
	_portrait.add_child(_portrait_letter)
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 6)
	row.add_child(column)
	_name_label = Label.new()
	_name_label.add_theme_font_size_override("font_size", 17)
	column.add_child(_name_label)
	_text = Label.new()
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.custom_minimum_size = Vector2(0, 54)
	_text.add_theme_font_size_override("font_size", 18)
	_text.add_theme_color_override("font_color", PAPER)
	_text.add_theme_constant_override("line_spacing", 4)
	column.add_child(_text)
	_choices_box = VBoxContainer.new()
	_choices_box.add_theme_constant_override("separation", 2)
	column.add_child(_choices_box)
	_hint = Label.new()
	_hint.text = "E  Continuar"
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_hint.add_theme_font_size_override("font_size", 13)
	_hint.add_theme_color_override("font_color", Color(PAPER, 0.5))
	column.add_child(_hint)
