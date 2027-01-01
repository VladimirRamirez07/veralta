extends Control
## Menu principal. De fondo, el mapa de Veralta dibujado a mano con los
## nombres de las zonas; a la izquierda, la tapa de cuero de la libreta con
## Continuar, Nueva partida, Cargar, Opciones y Salir.

const ISLAND_SCENE := "res://scenes/world/island.tscn"
const MAP_TEXTURE := "res://assets/ui/menu_map.png"
const PANEL_WIDTH: float = 540.0

var page: String = "main"
var continue_button: InkButton
var new_button: InkButton

var _map: TextureRect
var _labels: Control
var _main: VBoxContainer
var _options: OptionsPanel
var _slots: SlotsPanel
var _fade: ColorRect
var _time: float = 0.0
var _starting: bool = false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().paused = false
	Game.sound().clear_ambience()
	Game.sound().play_music("menu", 1.5)
	_build()
	_refresh()
	show_page("main")
	Game.settings().changed.connect(_refresh)
	_fade.color.a = 1.0
	create_tween().tween_property(_fade, "color:a", 0.0, 0.8)


func _process(delta: float) -> void:
	# El mapa se mueve muy despacio, como si alguien lo mirara de cerca.
	_time += delta
	var drift := Vector2(sin(_time * 0.05) * 18.0, cos(_time * 0.04) * 12.0)
	# El mapa cubre todo lo que queda a la derecha de la libreta.
	var view := get_viewport_rect().size
	var side := maxf(view.y * 1.12, (view.x - PANEL_WIDTH) * 1.04)
	if not is_equal_approx(_map.size.x, side):
		_map.size = Vector2(side, side)
		_labels.size = _map.size
		_labels.queue_redraw()
	var center := Vector2(PANEL_WIDTH + (view.x - PANEL_WIDTH) * 0.5, view.y * 0.5)
	_map.position = center - _map.size * 0.5 + drift
	_labels.position = _map.position


func _refresh() -> void:
	var saves: Node = Game.saves()
	var latest: int = saves.latest_slot()
	continue_button.visible = latest >= 0
	if latest >= 0:
		var info: Dictionary = saves.info(latest)
		continue_button.detail = "%s  ·  %s  ·  %s" % [tr(info.chapter), tr(info.zone), saves.format_playtime(info.playtime)]
	_labels.queue_redraw()


func show_page(name_value: String) -> void:
	page = name_value
	_main.visible = page == "main"
	_options.visible = page == "options"
	_slots.visible = page == "load"
	if page == "load":
		_slots.set_mode("load")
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
	if (event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause")) and page != "main":
		show_page("main")
		get_viewport().set_input_as_handled()


func continue_game() -> void:
	start_from_slot(Game.saves().latest_slot())


func new_game() -> void:
	Game.saves().begin_new()
	_go_to_island()


func start_from_slot(slot: int) -> void:
	if slot < 0 or not Game.saves().begin_load(slot):
		return
	_go_to_island()


func _go_to_island() -> void:
	if _starting:
		return
	_starting = true
	var tween := create_tween()
	tween.tween_property(_fade, "color:a", 1.0, 0.6)
	tween.tween_callback(func() -> void: get_tree().change_scene_to_file(ISLAND_SCENE))


# --- construccion -----------------------------------------------------------------------

func _build() -> void:
	var sea := ColorRect.new()
	sea.color = Color(0.72, 0.79, 0.79)
	sea.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(sea)
	_map = TextureRect.new()
	_map.texture = load(MAP_TEXTURE)
	_map.size = Vector2(1150, 1150)
	_map.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_map.stretch_mode = TextureRect.STRETCH_SCALE
	_map.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_map)
	_labels = Control.new()
	_labels.size = _map.size
	_labels.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_labels.draw.connect(_draw_map_labels)
	add_child(_labels)
	# Sombra suave del borde de la libreta sobre el mapa.
	var shade := TextureRect.new()
	var grad := Gradient.new()
	grad.set_color(0, Color(0, 0, 0, 0.42))
	grad.set_color(1, Color(0, 0, 0, 0.0))
	var gt := GradientTexture2D.new()
	gt.gradient = grad
	gt.width = 64
	gt.height = 4
	shade.texture = gt
	shade.stretch_mode = TextureRect.STRETCH_SCALE
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shade.anchor_bottom = 1.0
	shade.offset_left = PANEL_WIDTH
	shade.offset_right = PANEL_WIDTH + 90.0
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)
	var panel := PanelContainer.new()
	var style := UiKit.leather_style(0, 0)
	style.shadow_size = 0
	style.border_width_left = 0
	style.border_width_top = 0
	style.border_width_bottom = 0
	style.border_width_right = 3
	panel.add_theme_stylebox_override("panel", style)
	panel.anchor_bottom = 1.0
	panel.offset_right = PANEL_WIDTH
	add_child(panel)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 56)
	margin.add_theme_constant_override("margin_right", 40)
	margin.add_theme_constant_override("margin_top", 70)
	margin.add_theme_constant_override("margin_bottom", 40)
	panel.add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 0)
	margin.add_child(column)
	column.add_child(UiKit.label("VERALTA", 64, UiKit.PAPER, true))
	var tagline := UiKit.label("Una isla por dibujar", 17, UiKit.GOLD, true)
	column.add_child(tagline)
	column.add_child(UiKit.spacer(18))
	var line := UiKit.rule(Color(UiKit.GOLD, 0.45))
	line.custom_minimum_size = Vector2(70, 2)
	line.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	column.add_child(line)
	column.add_child(UiKit.spacer(46))
	var pages := Control.new()
	pages.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(pages)
	_main = VBoxContainer.new()
	_main.add_theme_constant_override("separation", 4)
	_main.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	pages.add_child(_main)
	continue_button = InkButton.new("Continuar")
	continue_button.font_size = 26
	continue_button.pressed.connect(continue_game)
	_main.add_child(continue_button)
	new_button = InkButton.new("Nueva partida")
	new_button.font_size = 26
	new_button.pressed.connect(new_game)
	_main.add_child(new_button)
	var load_button := InkButton.new("Cargar partida")
	load_button.font_size = 26
	load_button.pressed.connect(func() -> void: show_page("load"))
	_main.add_child(load_button)
	var options_button := InkButton.new("Opciones")
	options_button.font_size = 26
	options_button.pressed.connect(func() -> void: show_page("options"))
	_main.add_child(options_button)
	var quit_button := InkButton.new("Salir del juego")
	quit_button.font_size = 26
	quit_button.pressed.connect(func() -> void: Game.sound().quit_game())
	_main.add_child(quit_button)
	_options = OptionsPanel.new()
	_options.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_options.back.connect(func() -> void: show_page("main"))
	pages.add_child(_options)
	_slots = SlotsPanel.new()
	_slots.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_slots.back.connect(func() -> void: show_page("main"))
	_slots.chosen.connect(start_from_slot)
	pages.add_child(_slots)
	var footer := UiKit.label("v%s" % ProjectSettings.get_setting("application/config/version"), 13, Color(UiKit.PAPER, 0.35))
	column.add_child(footer)
	_fade = ColorRect.new()
	_fade.color = Color(0, 0, 0, 0)
	_fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_fade)


## Nombres de las zonas y una rosa de los vientos, con tinta, sobre el mapa.
func _draw_map_labels() -> void:
	var font := UiKit.serif()
	var s := _map.size.x
	var ink := Color(UiKit.INK, 0.82)
	for zone in IslandData.ZONES:
		var c: Vector2 = zone.center
		var uv := MapData.world_to_uv(c.x, c.y)
		var p := uv * s
		var text := tr(zone.name).to_upper()
		var fs := maxi(8, int(15.0 * s / 1150.0))
		var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		_labels.draw_string(font, p - Vector2(w * 0.5, 0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, ink)
	# Rosa de los vientos abajo a la derecha del mapa.
	var center := Vector2(s * 0.86, s * 0.78)
	var r := 38.0 * s / 1150.0
	for k in 8:
		var a := TAU * k / 8.0 - PI / 2.0
		var long := r if k % 2 == 0 else r * 0.55
		var tip := center + Vector2(cos(a), sin(a)) * long
		var left := center + Vector2(cos(a - 0.35), sin(a - 0.35)) * long * 0.22
		var right := center + Vector2(cos(a + 0.35), sin(a + 0.35)) * long * 0.22
		_labels.draw_colored_polygon(PackedVector2Array([center, left, tip]), Color(UiKit.INK, 0.75))
		_labels.draw_colored_polygon(PackedVector2Array([center, tip, right]), Color(UiKit.INK, 0.35))
	_labels.draw_arc(center, r * 0.62, 0, TAU, 40, Color(UiKit.INK, 0.5), 1.2)
	_labels.draw_string(font, center + Vector2(-5, -r - 8), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, ink)
