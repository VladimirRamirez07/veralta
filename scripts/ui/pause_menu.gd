class_name PauseMenu
extends Control
## Menu de pausa (Esc o Start). Pausa el juego y permite guardar en una
## ranura, cargar otra partida, cambiar opciones o volver al menu principal.

signal opened
signal closed

const ISLAND_SCENE := "res://scenes/world/island.tscn"
const MENU_SCENE := "res://scenes/menu/main_menu.tscn"

var island: Node
var is_open: bool = false
var page: String = "main"

var _main: VBoxContainer
var _options: OptionsPanel
var _slots: SlotsPanel
var _info: Label
var _notice: Label
var _quit_button: InkButton
var _quit_confirm: bool = false
var _previous_mouse_mode: Input.MouseMode = Input.MOUSE_MODE_VISIBLE


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_preset(Control.PRESET_FULL_RECT)
	visible = false
	_build()


func setup(world: Node) -> void:
	island = world


func open() -> void:
	if is_open:
		return
	is_open = true
	visible = true
	_previous_mouse_mode = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().paused = true
	Game.state().ui_busy = true
	_quit_confirm = false
	_quit_button.text = "Salir al menú principal"
	_notice.text = ""
	_refresh_info()
	show_page("main")
	opened.emit()


func close() -> void:
	if not is_open:
		return
	is_open = false
	visible = false
	get_tree().paused = false
	Game.state().ui_busy = false
	Input.mouse_mode = _previous_mouse_mode
	closed.emit()


func show_page(name_value: String) -> void:
	page = name_value
	_main.visible = page == "main"
	_options.visible = page == "options"
	_slots.visible = page == "save" or page == "load"
	if _slots.visible:
		_slots.set_mode(page)
	_focus_page.call_deferred()


func _focus_page() -> void:
	match page:
		"main":
			UiKit.focus_first(_main)
		"options":
			_options.focus()
		_:
			_slots.focus()


func _unhandled_input(event: InputEvent) -> void:
	if not is_open:
		return
	if event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel"):
		if page == "main":
			close()
		else:
			show_page("main")
		get_viewport().set_input_as_handled()


func _refresh_info() -> void:
	if island == null:
		return
	var zone: Dictionary = IslandData.zone_by_id(island.zone_tracker.current_zone_id)
	var parts := [tr(island.chapter())]
	if not zone.is_empty():
		parts.append(tr(zone.name))
	parts.append(tr("Tiempo jugado %s") % Game.saves().format_playtime(island.playtime))
	parts.append(tr("Mapa %d%%") % roundi(island.map_data.explored_ratio() * 100.0))
	_info.text = "  ·  ".join(parts)


func save_to(slot: int) -> void:
	if island and island.save_to(slot):
		_notice.text = tr("Partida guardada en la ranura %d") % slot
	else:
		_notice.text = tr("No se pudo guardar la partida")
	show_page("main")


func load_slot(slot: int) -> void:
	if not Game.saves().begin_load(slot):
		_notice.text = tr("No se pudo cargar la partida")
		show_page("main")
		return
	get_tree().paused = false
	Game.state().ui_busy = false
	get_tree().change_scene_to_file(ISLAND_SCENE)


func quit_to_menu() -> void:
	if not _quit_confirm:
		_quit_confirm = true
		_quit_button.text = "¿Salir? Lo que no guardaste se pierde"
		return
	get_tree().paused = false
	Game.state().ui_busy = false
	get_tree().change_scene_to_file(MENU_SCENE)


func _build() -> void:
	var backdrop := ColorRect.new()
	backdrop.color = Color(0.04, 0.05, 0.06, 0.66)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(backdrop)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var sheet := PanelContainer.new()
	sheet.custom_minimum_size = Vector2(560, 0)
	sheet.add_theme_stylebox_override("panel", UiKit.leather_style(6, 30))
	center.add_child(sheet)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 4)
	sheet.add_child(column)
	_main = VBoxContainer.new()
	_main.add_theme_constant_override("separation", 2)
	column.add_child(_main)
	_main.add_child(UiKit.label("Pausa", 34, UiKit.PAPER, true))
	_info = UiKit.label("", 14, Color(UiKit.PAPER, 0.6))
	_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_main.add_child(_info)
	_main.add_child(UiKit.spacer(14))
	_main.add_child(UiKit.rule())
	_main.add_child(UiKit.spacer(8))
	var items := [
		["Continuar", close],
		["Guardar partida", func() -> void: show_page("save")],
		["Cargar partida", func() -> void: show_page("load")],
		["Opciones", func() -> void: show_page("options")],
	]
	for item in items:
		var b := InkButton.new(item[0])
		b.pressed.connect(item[1])
		_main.add_child(b)
	_quit_button = InkButton.new("Salir al menú principal")
	_quit_button.pressed.connect(quit_to_menu)
	_main.add_child(_quit_button)
	_main.add_child(UiKit.spacer(8))
	_notice = UiKit.label("", 14, UiKit.GOLD)
	_main.add_child(_notice)
	_options = OptionsPanel.new()
	_options.back.connect(func() -> void: show_page("main"))
	column.add_child(_options)
	_slots = SlotsPanel.new()
	_slots.back.connect(func() -> void: show_page("main"))
	_slots.chosen.connect(func(slot: int) -> void:
		if page == "save":
			save_to(slot)
		else:
			load_slot(slot))
	column.add_child(_slots)
	var hint := UiKit.label("Flechas: elegir    Enter: aceptar    Esc: volver", 13, Color(UiKit.PAPER, 0.4))
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(UiKit.spacer(10))
	column.add_child(hint)
