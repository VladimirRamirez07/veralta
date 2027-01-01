class_name OptionsPanel
extends VBoxContainer
## Las opciones del juego, en el menu principal y en la pausa. Cada cambio se
## aplica y se guarda al momento.

signal back

var rows: Dictionary = {}


func _ready() -> void:
	add_theme_constant_override("separation", 2)
	add_child(UiKit.label("Opciones", 30, UiKit.PAPER, true))
	add_child(UiKit.spacer(10))
	var s: Node = Game.settings()
	_add("language", OptionRow.choice("Idioma", ["es", "en"], ["Español", "English"], s.language))
	_add("volume", OptionRow.slider("Volumen", 0.0, 1.0, 0.05, s.volume))
	_add("music_volume", OptionRow.slider("Música", 0.0, 1.0, 0.05, s.music_volume))
	_add("effects_volume", OptionRow.slider("Efectos", 0.0, 1.0, 0.05, s.effects_volume))
	_add("sensitivity", OptionRow.slider("Sensibilidad de la cámara", 0.25, 2.5, 0.05, s.sensitivity, false))
	_add("invert_x", OptionRow.choice("Invertir cámara horizontal", [false, true], ["No", "Sí"], s.invert_x))
	_add("invert_y", OptionRow.choice("Invertir cámara vertical", [false, true], ["No", "Sí"], s.invert_y))
	_add("quality", OptionRow.choice("Calidad gráfica", [0, 1, 2], ["Baja", "Media", "Alta"], s.quality))
	_add("fullscreen", OptionRow.choice("Pantalla completa", [false, true], ["No", "Sí"], s.fullscreen))
	add_child(UiKit.spacer(12))
	add_child(UiKit.rule())
	add_child(UiKit.spacer(6))
	var reset := InkButton.new("Restablecer valores")
	reset.font_size = 18
	reset.pressed.connect(_reset)
	add_child(reset)
	var back_button := InkButton.new("Volver")
	back_button.font_size = 18
	back_button.pressed.connect(func() -> void: back.emit())
	add_child(back_button)


func _add(key: String, row: OptionRow) -> void:
	rows[key] = row
	row.value_changed.connect(func(v: Variant) -> void:
		Game.settings().set_value(key, v)
		Game.sound().play_ui("ui_click", -4.0))
	add_child(row)


func _reset() -> void:
	Game.settings().reset_defaults()
	var s: Node = Game.settings()
	for key in rows:
		var row: OptionRow = rows[key]
		if row.is_slider():
			row.number = float(s.get(key))
		else:
			row.index = maxi(row.values.find(s.get(key)), 0)
		row.queue_redraw()


func focus() -> void:
	(rows.language as Control).grab_focus()
