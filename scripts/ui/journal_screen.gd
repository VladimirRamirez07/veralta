class_name JournalScreen
extends Control
## El diario de Lia. Se abre con J (RB en el mando), pausa el juego y tiene
## cuatro pestanas: Misiones, Inventario, Diario de Elias y Coleccion.
## A y D (o clic) cambian de pestana; W y S (o clic) eligen en la lista.

signal opened
signal closed

const SHEET_COLOR := Color(0.2, 0.15, 0.11)
const PAPER := Color(0.94, 0.89, 0.78)
const PAPER_DARK := Color(0.88, 0.82, 0.69)
const INK := Color(0.28, 0.2, 0.14)
const INK_SOFT := Color(0.45, 0.36, 0.27)
const GOLD := Color(0.72, 0.5, 0.12)
const TABS: Array[String] = ["Misiones", "Inventario", "Diario de Elías", "Colección"]
const PAGES_PATH := "res://data/elias_pages_es.json"

var quests: QuestLog
var inventory: Inventory
var map_data: MapData
var is_open: bool = false
var tab: int = 0
var selected: int = 0

var _tab_buttons: Array[Button] = []
var _list: VBoxContainer
var _detail: VBoxContainer
var _entries: Array = []
var _pages: Array = []
var _previous_mouse_mode: Input.MouseMode = Input.MOUSE_MODE_VISIBLE


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PAGES_PATH))
	_pages = parsed if parsed is Array else []
	_build()


func setup(quest_log: QuestLog, inv: Inventory, data: MapData) -> void:
	quests = quest_log
	inventory = inv
	map_data = data


func open() -> void:
	if is_open or quests == null or Game.state().ui_busy:
		return
	is_open = true
	visible = true
	_previous_mouse_mode = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().paused = true
	set_tab(tab)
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


func set_tab(index: int) -> void:
	tab = wrapi(index, 0, TABS.size())
	selected = 0
	for k in _tab_buttons.size():
		_tab_buttons[k].set_pressed_no_signal(k == tab)
	_refresh()


func select(index: int) -> void:
	if _entries.is_empty():
		return
	selected = clampi(index, 0, _entries.size() - 1)
	_refresh()


## Textos de la lista actual (para las pruebas).
func entry_titles() -> Array[String]:
	var out: Array[String] = []
	for e in _entries:
		out.append(str(e.title))
	return out


func detail_text() -> String:
	var parts: PackedStringArray = []
	for child in _detail.get_children():
		if child is Label:
			parts.append((child as Label).text)
	return "\n".join(parts)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("journal"):
		toggle()
		get_viewport().set_input_as_handled()
		return
	if not is_open:
		return
	if event.is_action_pressed("pause"):
		close()
	elif event.is_action_pressed("move_left"):
		set_tab(tab - 1)
	elif event.is_action_pressed("move_right"):
		set_tab(tab + 1)
	elif event.is_action_pressed("move_forward"):
		select(selected - 1)
	elif event.is_action_pressed("move_back"):
		select(selected + 1)
	elif event.is_action_pressed("interact") and tab == 0 and not _entries.is_empty():
		_track(_entries[selected])
	get_viewport().set_input_as_handled()


# --- contenido de cada pestana -----------------------------------------------------

func _refresh() -> void:
	match tab:
		0: _entries = _quest_entries()
		1: _entries = _item_entries()
		2: _entries = _page_entries()
		3: _entries = _collection_entries()
	selected = clampi(selected, 0, maxi(_entries.size() - 1, 0))
	_fill_list()
	_fill_detail()


func _quest_entries() -> Array:
	var out := []
	for id in quests.active_ids():
		out.append({"title": QuestLog.definitions()[id].title, "id": id, "state": "active"})
	for id in quests.done_ids():
		out.append({"title": QuestLog.definitions()[id].title, "id": id, "state": "done"})
	return out


func _item_entries() -> Array:
	var out := []
	for category in ["key", "quest"]:
		for id in inventory.ids_in(category):
			var def := Inventory.definition(id)
			var title: String = def.name
			if inventory.count(id) > 1:
				title += "  x%d" % inventory.count(id)
			out.append({"title": title, "id": id})
	return out


func _page_entries() -> Array:
	var found := inventory.count("elias_page")
	var out := []
	for k in _pages.size():
		out.append({"title": tr("Página %d") % (k + 1) if k < found else tr("Página sin encontrar"), "index": k, "found": k < found})
	return out


func _collection_entries() -> Array:
	var out := []
	for id in ["elias_page", "echo", "sketch"]:
		var def := Inventory.definition(id)
		out.append({"title": "%s   %d / %d" % [def.name, inventory.count(id), int(def.total)], "id": id})
	out.append({"title": tr("Mapa explorado   %d%%") % roundi(map_data.explored_ratio() * 100.0), "id": "map"})
	return out


func _fill_list() -> void:
	for child in _list.get_children():
		child.queue_free()
	if _entries.is_empty():
		_list.add_child(_text("Nada por aquí todavía.", 15, INK_SOFT))
		return
	var last_state := ""
	for k in _entries.size():
		var e: Dictionary = _entries[k]
		if tab == 0 and e.state != last_state:
			last_state = e.state
			_list.add_child(_text("ACTIVAS" if e.state == "active" else "COMPLETADAS", 12, INK_SOFT))
		var b := Button.new()
		b.text = str(e.title)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.focus_mode = Control.FOCUS_NONE
		b.clip_text = true
		b.add_theme_font_size_override("font_size", 15)
		var dim: bool = (tab == 0 and e.state == "done") or (tab == 2 and not e.found)
		_style_entry(b, k == selected, dim)
		if tab == 0 and e.state == "active" and quests.tracked == e.id:
			b.text = "◆  " + b.text
		var idx := k
		b.pressed.connect(func() -> void: select(idx))
		_list.add_child(b)


func _fill_detail() -> void:
	for child in _detail.get_children():
		child.queue_free()
	if _entries.is_empty():
		return
	var e: Dictionary = _entries[selected]
	match tab:
		0: _quest_detail(e)
		1: _item_detail(e)
		2: _page_detail(e)
		3: _collection_detail(e)


func _quest_detail(e: Dictionary) -> void:
	var def: Dictionary = QuestLog.definitions()[e.id]
	_detail.add_child(_text(def.title, 24, INK))
	var kind := "Historia principal" if def.get("kind") == "main" else "Misión secundaria"
	_detail.add_child(_text("%s  ·  %s" % [tr(kind), def.giver], 13, GOLD))
	_detail.add_child(_text(def.description, 15, INK_SOFT, true))
	_detail.add_child(_rule())
	var step := quests.step(e.id)
	var done: bool = e.state == "done"
	for k in (def.objectives as Array).size():
		if not done and k > step:
			break
		var obj: Dictionary = def.objectives[k]
		var complete := done or k < step
		var line := ("✓  " if complete else "•  ") + str(obj.text)
		var prog := quests.objective_progress(obj)
		if not complete and not prog.is_empty():
			line += "   (%d/%d)" % [prog[0], prog[1]]
		_detail.add_child(_text(line, 15, INK_SOFT if complete else INK, true))
	if e.state == "active":
		var b := Button.new()
		b.text = "Siguiendo en pantalla" if quests.tracked == e.id else "Seguir esta misión  (E)"
		b.focus_mode = Control.FOCUS_NONE
		b.disabled = quests.tracked == e.id
		b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		b.pressed.connect(func() -> void: _track(e))
		_detail.add_child(b)
	if done:
		_detail.add_child(_text("Completada", 15, GOLD))


func _item_detail(e: Dictionary) -> void:
	var def := Inventory.definition(e.id)
	_detail.add_child(_text(def.name, 24, INK))
	_detail.add_child(_text("Objeto clave" if def.category == "key" else "Objeto de misión", 13, GOLD))
	_detail.add_child(_text(def.description, 15, INK_SOFT, true))


func _page_detail(e: Dictionary) -> void:
	if not e.found:
		_detail.add_child(_text("Página sin encontrar", 22, INK_SOFT))
		_detail.add_child(_text("Elías dejó hojas de su libreta por toda la isla.", 15, INK_SOFT, true))
		return
	_detail.add_child(_text(tr("Página %d") % (e.index + 1), 22, INK))
	_detail.add_child(_rule())
	_detail.add_child(_text(tr(str(_pages[e.index])), 16, INK, true))


func _collection_detail(e: Dictionary) -> void:
	if e.id == "map":
		_detail.add_child(_text("El mapa de Veralta", 22, INK))
		_detail.add_child(_text("Llegar al 100% de la tierra firme dibujada completa el mapa de Elías.", 15, INK_SOFT, true))
		return
	var def := Inventory.definition(e.id)
	_detail.add_child(_text(def.name, 22, INK))
	_detail.add_child(_text(def.description, 15, INK_SOFT, true))
	if e.id == "echo":
		var n := inventory.count("echo")
		var next := (floori(n / 10.0) + 1) * 10
		_detail.add_child(_text(tr("Próxima mejora de la linterna: %d Ecos") % next if n < 30 else tr("La linterna ya tiene todas sus mejoras."), 15, GOLD, true))


func _track(e: Dictionary) -> void:
	if e.get("state") == "active":
		quests.tracked = e.id
		quests.changed.emit()
		_refresh()


# --- construccion ------------------------------------------------------------------

func _build() -> void:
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
	sheet_style.set_content_margin_all(16)
	sheet_style.shadow_color = Color(0, 0, 0, 0.45)
	sheet_style.shadow_size = 18
	sheet_style.border_color = Color(0.36, 0.27, 0.19)
	sheet_style.set_border_width_all(2)
	sheet.add_theme_stylebox_override("panel", sheet_style)
	center.add_child(sheet)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	sheet.add_child(column)
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 6)
	column.add_child(tabs)
	var group := ButtonGroup.new()
	for k in TABS.size():
		var b := Button.new()
		b.text = TABS[k]
		b.toggle_mode = true
		b.button_group = group
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_size_override("font_size", 15)
		_style_tab(b)
		var idx := k
		b.pressed.connect(func() -> void: set_tab(idx))
		tabs.add_child(b)
		_tab_buttons.append(b)
	var paper := PanelContainer.new()
	paper.custom_minimum_size = Vector2(860, 500)
	var paper_style := StyleBoxFlat.new()
	paper_style.bg_color = PAPER
	paper_style.set_corner_radius_all(4)
	paper_style.set_content_margin_all(22)
	paper.add_theme_stylebox_override("panel", paper_style)
	column.add_child(paper)
	var split := HBoxContainer.new()
	split.add_theme_constant_override("separation", 22)
	paper.add_child(split)
	var list_scroll := ScrollContainer.new()
	list_scroll.custom_minimum_size = Vector2(280, 0)
	list_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	split.add_child(list_scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 2)
	list_scroll.add_child(_list)
	var divider := ColorRect.new()
	divider.color = Color(INK, 0.18)
	divider.custom_minimum_size = Vector2(1, 0)
	split.add_child(divider)
	var detail_scroll := ScrollContainer.new()
	detail_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detail_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	split.add_child(detail_scroll)
	_detail = VBoxContainer.new()
	_detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_detail.add_theme_constant_override("separation", 10)
	detail_scroll.add_child(_detail)
	var hint := Label.new()
	hint.text = "A / D: pestañas    W / S: elegir    E: seguir misión    J o Esc: cerrar"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_font_size_override("font_size", 13)
	hint.add_theme_color_override("font_color", Color(PAPER, 0.65))
	column.add_child(hint)


func _text(text: String, font_size_px: int, color: Color, wrapped: bool = false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", font_size_px)
	l.add_theme_color_override("font_color", color)
	if wrapped:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size = Vector2(480, 0)
	return l


func _rule() -> ColorRect:
	var r := ColorRect.new()
	r.color = Color(INK, 0.15)
	r.custom_minimum_size = Vector2(0, 1)
	return r


func _style_entry(b: Button, active: bool, dim: bool) -> void:
	var box := StyleBoxFlat.new()
	box.bg_color = Color(INK, 0.1) if active else Color(0, 0, 0, 0)
	box.set_corner_radius_all(3)
	box.content_margin_left = 10
	box.content_margin_right = 10
	box.content_margin_top = 6
	box.content_margin_bottom = 6
	box.border_color = GOLD if active else Color(0, 0, 0, 0)
	box.border_width_left = 3
	var hover := box.duplicate() as StyleBoxFlat
	hover.bg_color = Color(INK, 0.07)
	b.add_theme_stylebox_override("normal", box)
	b.add_theme_stylebox_override("pressed", box)
	b.add_theme_stylebox_override("hover", hover if not active else box)
	var color := INK_SOFT if dim else INK
	b.add_theme_color_override("font_color", color)
	b.add_theme_color_override("font_hover_color", INK)
	b.add_theme_color_override("font_pressed_color", INK)


func _style_tab(b: Button) -> void:
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.29, 0.22, 0.16)
	normal.set_corner_radius_all(4)
	normal.content_margin_left = 16
	normal.content_margin_right = 16
	normal.content_margin_top = 7
	normal.content_margin_bottom = 7
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color(0.36, 0.28, 0.2)
	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = PAPER
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", pressed)
	b.add_theme_stylebox_override("hover_pressed", pressed)
	b.add_theme_color_override("font_color", Color(PAPER, 0.85))
	b.add_theme_color_override("font_hover_color", PAPER)
	b.add_theme_color_override("font_pressed_color", INK)
	b.add_theme_color_override("font_hover_pressed_color", INK)
