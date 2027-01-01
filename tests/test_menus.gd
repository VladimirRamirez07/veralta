extends SceneTree

## Pruebas de los menus, las opciones y el idioma (CI).
## Uso: godot --headless --path . --script res://tests/test_menus.gd
##
## 1. Traducciones: todo texto de los datos tiene su version en ingles.
## 2. Idioma: al cambiarlo, la interfaz, los objetos, las misiones y los
##    dialogos salen en ingles, y al volver salen en espanol.
## 3. Opciones: se guardan en el archivo y se vuelven a leer.
## 4. Menu principal: sin partidas no hay "Continuar"; con una partida si.
##    "Nueva partida" entra a la isla con todo de cero.
## 5. Pausa: Esc la abre y la cierra, pausa el juego, guarda en una ranura y
##    "Salir al menu principal" pide confirmacion.

const MENU: String = "res://scenes/menu/main_menu.tscn"
const TEST_DIR: String = "user://test_saves_menu"
const TEST_SETTINGS: String = "user://test_settings.cfg"

var _failures: Array[String] = []
var _gs: Node
var _saves: Node
var _settings: Node


func _initialize() -> void:
	_gs = root.get_node("GameState")
	_saves = root.get_node("SaveManager")
	_settings = root.get_node("Settings")
	_saves.save_dir = TEST_DIR
	for slot in range(0, 4):
		_saves.delete(slot)
	_settings.path = TEST_SETTINGS
	_settings.reset_defaults()
	_gs.reset()
	_run()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _real(t: float) -> void:
	await create_timer(t).timeout


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)


func _press(action: String) -> void:
	var ev := InputEventAction.new()
	ev.action = action
	ev.pressed = true
	Input.parse_input_event(ev)
	var up := InputEventAction.new()
	up.action = action
	up.pressed = false
	Input.parse_input_event(up)


func _run() -> void:
	_test_coverage()
	await _test_language()
	_test_settings_file()
	await _test_main_menu()
	await _test_pause()
	_settings.reset_defaults()
	DirAccess.remove_absolute(TEST_SETTINGS)
	for slot in range(0, 4):
		_saves.delete(slot)
	_finish()


# --- 1. todo tiene traduccion -----------------------------------------------------------

func _test_coverage() -> void:
	var en: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://translations/en.json"))
	var missing: Array[String] = []
	var check := func(text: String) -> void:
		if text != "" and not en.has(text):
			missing.append(text)
	var dialogues: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/dialogues_es.json"))
	for who in dialogues:
		for convo in dialogues[who]:
			for line in convo.lines:
				check.call(str(line[0]))
				check.call(str(line[1]))
			for choice in convo.get("choices", []):
				check.call(str(choice.text))
				for line in choice.get("lines", []):
					check.call(str(line[1]))
	var talk: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/npc_talk_es.json"))
	for key in talk.hub:
		check.call(str(talk.hub[key]))
	for entry in talk.town.news:
		check.call(str(entry.text))
	for text in talk.town.chatter:
		check.call(str(text))
	for who in talk:
		if who == "hub" or who == "town":
			continue
		var person: Dictionary = talk[who]
		for slot in person.greet:
			for text in person.greet[slot]:
				check.call(str(text))
		for part in person.about:
			for text in part:
				check.call(str(text))
		for entry in person.news:
			check.call(str(entry.text))
		for key in ["again", "barks", "chatter", "bye"]:
			for text in person[key]:
				check.call(str(text))
	var items: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/items_es.json"))
	for id in items:
		check.call(str(items[id].name))
		check.call(str(items[id].description))
	var quests: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/quests_es.json"))
	for id in quests:
		check.call(str(quests[id].title))
		check.call(str(quests[id].description))
		for obj in quests[id].objectives:
			check.call(str(obj.text))
	for page in JSON.parse_string(FileAccess.get_file_as_string("res://data/elias_pages_es.json")):
		check.call(str(page))
	for zone in IslandData.ZONES:
		check.call(str(zone.name))
		check.call(str(zone.subtitle))
	for id in LookoutData.LOOKOUTS:
		check.call(str(LookoutData.LOOKOUTS[id].name))
	for id in Interiors.ROOMS:
		check.call(str(Interiors.ROOMS[id].name))
	_expect(missing.is_empty(), "Faltan %d traducciones al inglés, por ejemplo: %s" % [missing.size(), missing.slice(0, 3)])
	for value in en.values():
		_expect(not (char(0x2014) in str(value) or char(0x2013) in str(value)), "Una traducción tiene guion largo: %s" % value)


# --- 2. cambiar de idioma -----------------------------------------------------------------

func _test_language() -> void:
	_settings.set_value("language", "en")
	_expect(TranslationServer.get_locale().begins_with("en"), "El idioma pasa a inglés")
	_expect(TranslationServer.translate("Nueva partida") == "New game", "La interfaz sale en inglés")
	_expect(Inventory.definition("gloves").name == "Climbing gloves", "Los objetos salen en inglés")
	_expect(QuestLog.definitions().llegada.title == "Arrival at Veralta", "Las misiones salen en inglés")
	var box := DialogueBox.new()
	root.add_child(box)
	await _frames(2)
	box.start({"lines": [["Marisol", "Si ocupa algo, aquí estoy. La sopa de la casa siempre está lista."]]})
	await _frames(2)
	_expect(box.current_text().begins_with("If you need anything"), "Los diálogos salen en inglés")
	box.force_end()
	box.queue_free()
	_settings.set_value("language", "es")
	_expect(TranslationServer.translate("Nueva partida") == "Nueva partida", "Al volver, la interfaz sale en español")
	_expect(Inventory.definition("gloves").name == "Guantes de escalada", "Al volver, los objetos salen en español")


# --- 3. el archivo de opciones ----------------------------------------------------------

func _test_settings_file() -> void:
	_settings.set_value("sensitivity", 1.6)
	_settings.set_value("invert_y", true)
	_settings.set_value("quality", 0)
	_settings.sensitivity = 1.0
	_settings.invert_y = false
	_settings.quality = 2
	_settings.load_settings()
	_expect(is_equal_approx(_settings.sensitivity, 1.6) and _settings.invert_y and _settings.quality == 0, "Las opciones se guardan y se vuelven a leer")
	_settings.reset_defaults()
	_expect(_settings.quality == 2 and not _settings.invert_y, "Restablecer vuelve a los valores de fábrica")


# --- 4. el menu principal ---------------------------------------------------------------

func _test_main_menu() -> void:
	var menu: Control = load(MENU).instantiate()
	root.add_child(menu)
	current_scene = menu
	await _frames(5)
	_expect(not menu.continue_button.visible, "Sin partidas no aparece Continuar")
	_expect(menu.new_button.has_focus(), "Nueva partida tiene el foco")
	menu.show_page("options")
	await _frames(2)
	_expect(menu._options.visible and not menu._main.visible, "Opciones abre su página")
	var row: OptionRow = menu._options.rows.language
	row.change(1)
	_expect(_settings.language == "en", "Cambiar el idioma desde el menú lo aplica")
	row.change(1)
	_expect(_settings.language == "es", "Y se puede volver al español")
	_press("ui_cancel")
	await _frames(3)
	_expect(menu.page == "main", "Esc vuelve a la página principal")
	menu.queue_free()
	await _frames(2)
	# Con una partida guardada aparece Continuar, con su resumen.
	_saves.write(2, {"state": {"flags": {"met_marisol": true}}, "zone_name": "Puerto Niebla", "chapter": "Acto 1: La llegada", "playtime": 65.0})
	menu = load(MENU).instantiate()
	root.add_child(menu)
	current_scene = menu
	await _frames(5)
	_expect(menu.continue_button.visible and "Puerto Niebla" in menu.continue_button.detail, "Con una partida aparece Continuar con su resumen")
	_expect(menu.continue_button.has_focus(), "Continuar tiene el foco")
	menu.show_page("load")
	await _frames(2)
	var slots: SlotsPanel = menu._slots
	_expect(slots.buttons[1].disabled and not slots.buttons[2].disabled, "En Cargar solo se eligen ranuras con partida")
	# Nueva partida: todo de cero y a la isla.
	_gs.set_flag("algo_viejo")
	menu.new_game()
	await _real(1.2)
	await _frames(10)
	_expect(not _gs.has_flag("algo_viejo") and not _gs.has_flag("met_marisol"), "Nueva partida empieza de cero")
	_expect(current_scene != null and current_scene.name == "Island", "Nueva partida entra a la isla")


# --- 5. la pausa --------------------------------------------------------------------------

func _test_pause() -> void:
	var island: Node = current_scene
	if island == null or island.name != "Island":
		_failures.append("No se pudo probar la pausa sin la isla")
		return
	island.autosave_enabled = false
	# La cinematica de llegada se salta para probar la pausa.
	await _frames(5)
	island.cutscenes.skip()
	await _frames(10)
	var pause: PauseMenu = island.pause_menu
	_press("pause")
	await _frames(3)
	_expect(pause.is_open and paused, "Esc abre la pausa y pausa el juego")
	_press("pause")
	await _frames(3)
	_expect(not pause.is_open and not paused, "Esc otra vez cierra la pausa")
	# Con el diario abierto, Esc no abre la pausa.
	island.journal.open()
	await _frames(2)
	_press("pause")
	await _frames(3)
	_expect(not pause.is_open, "Con el diario abierto Esc no abre la pausa")
	await _frames(2)
	if island.journal.is_open:
		island.journal.close()
	await _frames(2)
	# Guardar desde la pausa.
	pause.open()
	pause.show_page("save")
	await _frames(2)
	_expect(pause._slots.buttons[0].disabled, "La ranura automática no se elige a mano")
	pause._slots.chosen.emit(3)
	await _frames(2)
	_expect(_saves.exists(3) and pause.page == "main", "Se guarda desde la pausa")
	# Sobrescribir pide confirmacion.
	pause.show_page("save")
	await _frames(2)
	var stamp: int = int(_saves.read(3).saved_at)
	pause._slots._on_pressed(3)
	_expect(pause.page == "save" and pause._slots._confirm_slot == 3, "Sobrescribir una ranura pide confirmación")
	pause.show_page("main")
	# Salir pide confirmacion.
	pause.quit_to_menu()
	await _frames(2)
	_expect(current_scene == island and pause._quit_confirm, "Salir al menú pide confirmación")
	pause.quit_to_menu()
	await _frames(10)
	_expect(current_scene != null and current_scene.name == "MainMenu" and not paused, "Salir lleva al menú principal")
	_expect(stamp > 0, "La partida guardada tiene fecha")


func _finish() -> void:
	if _failures.is_empty():
		print("OK test_menus: traducciones, idioma, opciones, menú principal y pausa")
		quit(0)
	else:
		for f in _failures:
			printerr("FAIL: " + f)
		quit(1)
