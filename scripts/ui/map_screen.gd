class_name MapScreen
extends Control
## Pantalla del mapa. Se abre con M o Tab (Back en el mando), pausa el juego y
## muestra lo que Lia ya dibujo de la isla. Clic izquierdo pone un marcador del
## tipo elegido, clic derecho quita el mas cercano y las teclas 1 a 4 eligen el
## tipo. Con mando: stick izquierdo mueve el cursor, A pone, X quita e Y cambia
## el tipo.

signal opened
signal closed

const MAP_IMAGE_SIZE: int = 512
const REMOVE_RADIUS_M: float = 22.0
const CURSOR_SPEED: float = 0.45

const SHEET_COLOR := Color(0.2, 0.15, 0.11)
const PAPER := Color(0.94, 0.89, 0.78)
const INK := Color(0.3, 0.22, 0.15)

var map_data: MapData
## Funcion que devuelve los puntos (x, z) de los objetivos de mision activos.
var quest_targets: Callable
var player: Player
var zone_tracker: ZoneTracker
var is_open: bool = false
var selected_type: int = MapData.MarkerType.TREASURE
var cursor_uv := Vector2(0.5, 0.5)
var gamepad_cursor_active: bool = false

var _mask_image: Image
var _mask_texture: ImageTexture
var _mask_dirty: bool = true
var _map_rect: TextureRect
var _overlay: MapOverlay
var _frame: Control
var _explored_label: Label
var _type_buttons: Array[Button] = []
var _previous_mouse_mode: Input.MouseMode = Input.MOUSE_MODE_VISIBLE


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	_build_ui()


## Conecta la pantalla con los datos del mapa y construye la imagen de la isla.
func setup(data: MapData, terrain: IslandTerrain, props: IslandProps, who: Player, tracker: ZoneTracker) -> void:
	map_data = data
	player = who
	zone_tracker = tracker
	var houses := PackedVector3Array()
	var plaza: Node3D = props.landmark_nodes.get("plaza")
	if plaza:
		for child in plaza.get_children():
			if child is Node3D and (child.name.begins_with("Casa") or child.name == "Posada"):
				houses.append((child as Node3D).global_position)
	var art := MapArt.build(terrain, MAP_IMAGE_SIZE, props.tree_positions, houses)
	_map_rect.texture = ImageTexture.create_from_image(art)
	_mask_image = Image.create(MapData.GRID, MapData.GRID, false, Image.FORMAT_L8)
	_mask_texture = ImageTexture.create_from_image(_mask_image)
	(_map_rect.material as ShaderMaterial).set_shader_parameter("reveal_mask", _mask_texture)
	map_data.revealed_changed.connect(func() -> void: _mask_dirty = true)
	map_data.markers_changed.connect(_overlay.queue_redraw)


func open() -> void:
	if is_open or map_data == null or Game.state().ui_busy:
		return
	is_open = true
	visible = true
	gamepad_cursor_active = false
	cursor_uv = Vector2(0.5, 0.5)
	_resize_sheet()
	_refresh()
	_previous_mouse_mode = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().paused = true
	opened.emit()


func close() -> void:
	if not is_open:
		return
	is_open = false
	visible = false
	get_tree().paused = false
	Input.mouse_mode = _previous_mouse_mode
	closed.emit()


func toggle() -> void:
	if is_open:
		close()
	else:
		open()


func set_selected_type(type: int) -> void:
	selected_type = clampi(type, 0, MapData.MarkerType.size() - 1)
	for k in _type_buttons.size():
		_type_buttons[k].set_pressed_no_signal(k == selected_type)


func place_marker_at_uv(uv: Vector2) -> bool:
	var ok := map_data.add_marker(selected_type, MapData.uv_to_world(uv))
	_overlay.queue_redraw()
	return ok


func remove_marker_at_uv(uv: Vector2) -> bool:
	var ok := map_data.remove_marker_near(MapData.uv_to_world(uv), REMOVE_RADIUS_M)
	_overlay.queue_redraw()
	return ok


func overlay() -> MapOverlay:
	return _overlay


func _process(delta: float) -> void:
	if not is_open:
		return
	if _mask_dirty:
		_update_mask()
	# El cursor solo lo mueve el stick del mando: WASD comparte las mismas
	# acciones, asi que se leen los ejes del mando directamente.
	var stick := Vector2(Input.get_joy_axis(0, JOY_AXIS_LEFT_X), Input.get_joy_axis(0, JOY_AXIS_LEFT_Y))
	if stick.length() > 0.25:
		gamepad_cursor_active = true
		cursor_uv = (cursor_uv + stick * CURSOR_SPEED * delta).clamp(Vector2.ZERO, Vector2.ONE)
	_overlay.queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("open_map"):
		toggle()
		get_viewport().set_input_as_handled()
		return
	if not is_open:
		return
	if event.is_action_pressed("pause"):
		close()
	elif event is InputEventKey and event.pressed and not event.echo:
		var key := (event as InputEventKey).physical_keycode
		if key >= KEY_1 and key <= KEY_4:
			set_selected_type(key - KEY_1)
	elif event is InputEventJoypadButton and event.pressed:
		if event.is_action("jump"):
			place_marker_at_uv(cursor_uv)
		elif event.is_action("interact"):
			remove_marker_at_uv(cursor_uv)
		elif event.is_action("lantern"):
			set_selected_type((selected_type + 1) % MapData.MarkerType.size())
	elif event is InputEventMouseMotion:
		gamepad_cursor_active = false
	get_viewport().set_input_as_handled()


func _on_map_gui_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.pressed):
		return
	var uv := (event as InputEventMouseButton).position / _overlay.size
	if event.button_index == MOUSE_BUTTON_LEFT:
		place_marker_at_uv(uv)
	elif event.button_index == MOUSE_BUTTON_RIGHT:
		remove_marker_at_uv(uv)


func _refresh() -> void:
	_update_mask()
	_explored_label.text = tr("Explorado  %d%%") % roundi(map_data.explored_ratio() * 100.0)
	_overlay.queue_redraw()


func _update_mask() -> void:
	_mask_dirty = false
	if _mask_image == null:
		return
	_mask_image.set_data(MapData.GRID, MapData.GRID, false, Image.FORMAT_L8, map_data.revealed)
	_mask_texture.update(_mask_image)
	_explored_label.text = tr("Explorado  %d%%") % roundi(map_data.explored_ratio() * 100.0)


func _resize_sheet() -> void:
	var side := clampf(get_viewport_rect().size.y * 0.7, 320.0, 680.0)
	_frame.custom_minimum_size = Vector2(side, side)


# --- construccion de la interfaz --------------------------------------------------

func _build_ui() -> void:
	var backdrop := ColorRect.new()
	backdrop.color = Color(0.05, 0.06, 0.07, 0.62)
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(backdrop)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	var sheet := PanelContainer.new()
	var sheet_style := StyleBoxFlat.new()
	sheet_style.bg_color = SHEET_COLOR
	sheet_style.set_corner_radius_all(6)
	sheet_style.set_content_margin_all(18)
	sheet_style.shadow_color = Color(0, 0, 0, 0.45)
	sheet_style.shadow_size = 18
	sheet_style.border_color = Color(0.36, 0.27, 0.19)
	sheet_style.set_border_width_all(2)
	sheet.add_theme_stylebox_override("panel", sheet_style)
	center.add_child(sheet)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	sheet.add_child(column)
	# Encabezado.
	var header := HBoxContainer.new()
	column.add_child(header)
	var title := Label.new()
	title.text = "Isla Veralta"
	title.add_theme_font_size_override("font_size", 26)
	title.add_theme_color_override("font_color", PAPER)
	header.add_child(title)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(spacer)
	_explored_label = Label.new()
	_explored_label.add_theme_font_size_override("font_size", 16)
	_explored_label.add_theme_color_override("font_color", Color(PAPER, 0.8))
	_explored_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header.add_child(_explored_label)
	# Mapa.
	_frame = Control.new()
	_frame.custom_minimum_size = Vector2(560, 560)
	# Que no se estire con el ancho de la fila de botones: el mapa es cuadrado.
	_frame.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	column.add_child(_frame)
	_map_rect = TextureRect.new()
	_map_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_map_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_map_rect.stretch_mode = TextureRect.STRETCH_SCALE
	_map_rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/map_reveal.gdshader")
	_map_rect.material = mat
	_map_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_frame.add_child(_map_rect)
	_overlay = MapOverlay.new()
	_overlay.screen = self
	_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_overlay.mouse_default_cursor_shape = Control.CURSOR_CROSS
	_overlay.gui_input.connect(_on_map_gui_input)
	_frame.add_child(_overlay)
	# Tipos de marcador.
	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 8)
	footer.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_child(footer)
	var group := ButtonGroup.new()
	for type in MapData.MarkerType.values():
		var b := _type_button(type, group)
		footer.add_child(b)
		_type_buttons.append(b)
	set_selected_type(selected_type)
	var hint := Label.new()
	hint.text = "Clic: poner marcador    Clic derecho: quitar    1-4: tipo    M o Esc: cerrar"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_font_size_override("font_size", 13)
	hint.add_theme_color_override("font_color", Color(PAPER, 0.65))
	column.add_child(hint)


func _type_button(type: int, group: ButtonGroup) -> Button:
	var b := Button.new()
	b.toggle_mode = true
	b.button_group = group
	b.focus_mode = Control.FOCUS_NONE
	b.text = "%d   %s" % [type + 1, tr(MapData.MARKER_NAMES[type])]
	b.custom_minimum_size = Vector2(0, 34)
	b.add_theme_font_size_override("font_size", 14)
	b.add_theme_constant_override("h_separation", 6)
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.29, 0.22, 0.16)
	normal.set_corner_radius_all(4)
	normal.content_margin_left = 34
	normal.content_margin_right = 12
	var hover := normal.duplicate()
	hover.bg_color = Color(0.36, 0.28, 0.2)
	var pressed := normal.duplicate()
	pressed.bg_color = PAPER
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", pressed)
	b.add_theme_stylebox_override("hover_pressed", pressed)
	b.add_theme_color_override("font_color", Color(PAPER, 0.85))
	b.add_theme_color_override("font_hover_color", PAPER)
	b.add_theme_color_override("font_pressed_color", INK)
	b.add_theme_color_override("font_hover_pressed_color", INK)
	b.pressed.connect(func() -> void: set_selected_type(type))
	b.draw.connect(func() -> void: MapGlyphs.marker(b, type, Vector2(18, b.size.y / 2.0), 6.0))
	return b
