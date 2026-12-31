class_name SlotsPanel
extends VBoxContainer
## Las ranuras de guardado. En modo "load" solo se eligen las que tienen una
## partida; en modo "save" no se puede escribir la automatica, y sobrescribir
## una ranura pide un segundo clic.

signal chosen(slot: int)
signal back

var mode: String = "load"
var buttons: Dictionary = {}
var _confirm_slot: int = -1
var _title: Label


func _ready() -> void:
	add_theme_constant_override("separation", 2)
	_title = UiKit.label("", 30, UiKit.PAPER, true)
	add_child(_title)
	add_child(UiKit.spacer(10))
	for slot in range(0, 4):
		var b := InkButton.new()
		b.font_size = 20
		var s := slot
		b.pressed.connect(func() -> void: _on_pressed(s))
		add_child(b)
		buttons[slot] = b
	add_child(UiKit.spacer(12))
	add_child(UiKit.rule())
	add_child(UiKit.spacer(6))
	var back_button := InkButton.new("Volver")
	back_button.font_size = 18
	back_button.pressed.connect(func() -> void: back.emit())
	add_child(back_button)
	refresh()


func set_mode(new_mode: String) -> void:
	mode = new_mode
	_confirm_slot = -1
	refresh()


func refresh() -> void:
	if _title == null:
		return
	_title.text = "Guardar partida" if mode == "save" else "Cargar partida"
	var saves: Node = Game.saves()
	for slot in buttons:
		var b: InkButton = buttons[slot]
		var info: Dictionary = saves.info(slot)
		var slot_name := tr("Guardado automático") if slot == 0 else tr("Ranura %d") % slot
		if slot == _confirm_slot:
			b.text = tr("¿Sobrescribir la %s? Elige otra vez") % slot_name.to_lower()
		else:
			b.text = slot_name
		if info.exists:
			b.detail = "%s  ·  %s  ·  %s  ·  %s" % [tr(info.chapter), tr(info.zone), saves.format_playtime(info.playtime), saves.format_date(info.saved_at)]
		else:
			b.detail = tr("Vacía")
		b.disabled = (mode == "load" and not info.exists) or (mode == "save" and slot == 0)
		b.queue_redraw()


func _on_pressed(slot: int) -> void:
	if mode == "save" and Game.saves().exists(slot) and _confirm_slot != slot:
		_confirm_slot = slot
		refresh()
		return
	_confirm_slot = -1
	chosen.emit(slot)


func focus() -> void:
	UiKit.focus_first(self)
