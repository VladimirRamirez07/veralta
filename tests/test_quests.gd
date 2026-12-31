extends SceneTree

## Pruebas de misiones, inventario, coleccionables y diario (se ejecutan en CI).
## Uso: godot --headless --path . --script res://tests/test_quests.gd
##
## 1. Datos: objetos, misiones y paginas del diario son validos y coherentes.
## 2. Inventario y registro de misiones por si solos: empezar, avanzar,
##    entregar, recompensas y guardado.
## 3. En la isla: los objetos estan sobre tierra firme, Lia los recoge con E,
##    los Ecos mejoran la linterna, el silbato llama a Kiko.
## 4. El diario: abre con J, pausa el juego, cambia de pestana y cierra.
## 5. Una mision completa de punta a punta: Recetas perdidas.

const ISLAND: String = "res://scenes/world/island.tscn"

var _world: Node3D
var _player: Player
var _failures: Array[String] = []
var _gs: Node


func _initialize() -> void:
	_gs = root.get_node("GameState")
	_gs.reset()
	_test_data()
	_test_logic()
	_gs.reset()
	_world = load(ISLAND).instantiate()
	_world.cinematics_enabled = false
	_world.autosave_enabled = false
	root.add_child(_world)
	current_scene = _world
	_run()


func _run() -> void:
	await _frames(10)
	_player = _world.player
	_world.day_night.frozen = true
	_world.day_night.set_time(10.0)
	_test_pickup_placement()
	await _test_pickups_and_upgrades()
	await _test_journal()
	await _test_recetas_flow()
	await _test_whistle()
	_finish()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _physics(n: int) -> void:
	for i in n:
		await physics_frame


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


# --- 1. datos ------------------------------------------------------------------------

func _test_data() -> void:
	var items := Inventory.definitions()
	var quests := QuestLog.definitions()
	_expect(items.size() >= 9, "Hay objetos definidos")
	_expect(quests.has("llegada") and quests.llegada.kind == "main", "La mision principal existe")
	for id in quests:
		var q: Dictionary = quests[id]
		_expect(q.has("title") and q.has("description"), "La mision %s tiene titulo y descripcion" % id)
		_expect((q.objectives as Array).size() > 0, "La mision %s tiene objetivos" % id)
		for obj in q.objectives:
			if obj.type == "collect":
				_expect(items.has(obj.item), "El objetivo %s.%s pide un objeto que existe" % [id, obj.id])
			elif obj.type == "visit":
				_expect(IslandData.LANDMARKS.has(obj.landmark), "El objetivo %s.%s va a un lugar que existe" % [id, obj.id])
		for item in q.get("start_items", {}):
			_expect(items.has(item), "La mision %s entrega un objeto que existe" % id)
	var pages: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/elias_pages_es.json"))
	_expect(pages is Array and (pages as Array).size() == int(items.elias_page.total), "Hay una entrada de diario por cada pagina de Elias")
	_expect(Collectibles.PAGE_SPOTS.size() == int(items.elias_page.total), "Hay un lugar por cada pagina")
	_expect(Collectibles.echo_spots().size() == int(items.echo.total), "Hay un lugar por cada Eco")
	_expect(Collectibles.VISTAS.size() == int(items.sketch.total), "Hay un lugar por cada vista")
	# Las misiones de entrega tienen su conversacion.
	var talks := {"quest_recetas_start": "marisol", "quest_recetas_done": "marisol", "quest_carga_done": "rosa", "quest_tesoro_start": "beto", "quest_tesoro_done": "beto"}
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/dialogues_es.json"))
	for flag in talks:
		var found := false
		for convo in data[talks[flag]]:
			if convo.get("set_flag", "") == flag:
				found = true
		_expect(found, "%s tiene una conversacion que marca %s" % [talks[flag], flag])


# --- 2. logica ----------------------------------------------------------------------

func _test_logic() -> void:
	var inv := Inventory.new()
	inv.add("echo", 3)
	_expect(inv.count("echo") == 3 and inv.has("echo", 3) and not inv.has("echo", 4), "El inventario cuenta")
	_expect(inv.remove("echo", 2) and inv.count("echo") == 1, "Se pueden quitar objetos")
	_expect(not inv.remove("echo", 5) and inv.count("echo") == 1, "No se quita mas de lo que hay")
	var quest_log := QuestLog.new()
	var rewards: Array = []
	quest_log.setup(inv, _gs, func(id: String, r: Dictionary) -> void: rewards.append([id, r]))
	quest_log.evaluate()
	_expect(quest_log.is_active("llegada") and quest_log.tracked == "llegada", "La mision principal empieza sola y se sigue")
	_expect(_gs.has_flag("q:llegada:marisol"), "El objetivo activo deja su bandera")
	_expect(not quest_log.is_active("recetas"), "Recetas no empieza sin hablar con Marisol")
	_gs.set_flag("met_marisol")
	quest_log.evaluate()
	_expect(quest_log.step("llegada") == 1 and not _gs.has_flag("q:llegada:marisol") and _gs.has_flag("q:llegada:taller"), "Hablar con Marisol avanza la mision")
	_gs.set_flag("quest_recetas_start")
	quest_log.evaluate()
	_expect(quest_log.is_active("recetas") and quest_log.tracked == "llegada", "Recetas empieza, pero se sigue la principal")
	inv.add("mushroom")
	inv.add("watercress")
	quest_log.evaluate()
	_expect(quest_log.step("recetas") == 2, "Dos ingredientes, dos objetivos")
	inv.add("mint")
	quest_log.evaluate()
	_expect(_gs.has_flag("q:recetas:entregar"), "Con los tres, toca entregarlos")
	_gs.set_flag("quest_recetas_done")
	quest_log.evaluate()
	_expect(quest_log.is_done("recetas"), "Recetas se completa")
	_expect(inv.count("mushroom") == 0 and inv.count("mint") == 0, "La entrega gasta los ingredientes")
	_expect(rewards.size() == 1 and rewards[0][0] == "recetas" and rewards[0][1].get("oil_capacity", 0) > 0, "La recompensa agranda la linterna")
	# Una visita se cumple solo cerca del lugar.
	_gs.set_flag("taller_visited")
	_gs.set_flag("met_ulises")
	quest_log.evaluate()
	var lookout: Vector2 = IslandData.LANDMARKS.lookout_bosque
	quest_log.evaluate(Vector3(lookout.x + 60.0, 0, lookout.y))
	_expect(quest_log.step("llegada") == 3, "Lejos del mirador no cuenta la visita")
	quest_log.evaluate(Vector3(lookout.x + 5.0, 0, lookout.y))
	_expect(quest_log.step("llegada") == 4, "Cerca del mirador si cuenta")
	# El tesoro entrega el mapa al empezar.
	_gs.set_flag("quest_tesoro_start")
	quest_log.evaluate()
	_expect(inv.count("treasure_map") == 1, "La mision del tesoro entrega el mapa de Beto")
	# Guardar y cargar.
	var saved := quest_log.to_dict()
	var log2 := QuestLog.new()
	log2.from_dict(saved)
	log2.setup(inv, _gs, Callable())
	_expect(log2.is_done("recetas") and log2.step("llegada") == 4, "El progreso se guarda y se carga")
	var inv2 := Inventory.new()
	inv2.from_dict(inv.to_dict())
	_expect(inv2.count("treasure_map") == 1, "El inventario se guarda y se carga")


# --- 3. en la isla -------------------------------------------------------------------

func _test_pickup_placement() -> void:
	var col: Collectibles = _world.collectibles
	var total := 15 + 30 + 12 + 3 + 5 + 1 + 3
	_expect(col.pickups.size() == total, "Estan todos los objetos en la isla (%d de %d)" % [col.pickups.size(), total])
	var bad := 0
	for id in col.pickups:
		var p: Vector3 = col.pickups[id].global_position
		if id in ["gear_llanos", "gear_islet"]:
			# Estos dos van arriba de una roca escalable.
			continue
		if p.y < IslandData.SEA_LEVEL + 0.5 or absf(p.y - IslandData.height_at(p.x, p.z)) > 1.5:
			bad += 1
	_expect(bad == 0, "Cada objeto esta sobre tierra firme (%d mal)" % bad)
	var positions: Array = []
	for id in col.pickups:
		positions.append(col.pickups[id].global_position)
	var close := 0
	for a in positions.size():
		for b in range(a + 1, positions.size()):
			if (positions[a] as Vector3).distance_to(positions[b]) < 3.0:
				close += 1
	_expect(close == 0, "Ningun objeto esta encima de otro (%d pares)" % close)


func _pick(id: String) -> bool:
	var col: Collectibles = _world.collectibles
	var p: Pickup = col.pickups.get(id)
	if p == null:
		return false
	var at := p.global_position
	_player.teleport(at + Vector3(0, 0.3, 1.6), 0.0)
	await _physics(8)
	_press("interact")
	await _frames(3)
	return not col.pickups.has(id)


func _test_pickups_and_upgrades() -> void:
	var lantern: Lantern = _player.lantern
	var cap0 := lantern.max_oil
	var rad0 := lantern.light_radius
	_expect(await _pick("page_01"), "Lia recoge una pagina con E")
	_expect(_world.inventory.count("elias_page") == 1, "La pagina queda en el inventario")
	_expect(_gs.has_flag("picked:page_01"), "La pagina queda marcada como recogida")
	_expect(_world.toasts.history.size() > 0 and "Página" in _world.toasts.history[-1], "Aparece el aviso de lo obtenido")
	var vista_id: String = "vista_" + Collectibles.VISTAS.keys()[0]
	var vp: Vector3 = _world.collectibles.pickups[vista_id].global_position
	_expect(await _pick(vista_id), "Lia dibuja una vista")
	_expect(_world.map_data.is_revealed(vp.x + 80.0, vp.z), "Dibujar una vista revela el mapa alrededor")
	# Las cajas no se pueden tomar sin conocer a Rosa.
	_expect(not await _pick("crate_1"), "Las cajas de Rosa estan selladas al principio")
	# Ecos: 10 mejoran el aceite, 20 la luz.
	for k in 9:
		_world.inventory.add("echo")
	_expect(is_equal_approx(lantern.max_oil, cap0), "Con 9 Ecos la linterna no cambia")
	_world.inventory.add("echo")
	_expect(lantern.max_oil > cap0, "Con 10 Ecos la linterna guarda mas aceite")
	for k in 10:
		_world.inventory.add("echo")
	_expect(lantern.light_radius > rad0, "Con 20 Ecos la luz llega mas lejos")


func _test_journal() -> void:
	var journal: JournalScreen = _world.journal
	_world.inventory.add("whistle")
	_press("journal")
	await _frames(3)
	_expect(journal.is_open and journal.visible and paused, "J abre el diario y pausa el juego")
	_expect(_gs.ui_busy, "Con el diario abierto no se interactua")
	_expect("Llegada a Veralta" in journal.entry_titles(), "La mision principal sale en el diario")
	_expect("Termina el mapa" in journal.detail_text() or "Marisol" in journal.detail_text() or journal.detail_text().length() > 20, "El diario muestra el detalle de la mision")
	_press("move_right")
	await _frames(2)
	_expect(journal.tab == 1 and journal.entry_titles().size() > 0, "D pasa a la pestana de inventario")
	_press("move_right")
	await _frames(2)
	_expect(journal.tab == 2 and journal.entry_titles().size() == 15, "El diario de Elias tiene sus 15 paginas")
	_expect(journal.detail_text().length() > 40, "La pagina recogida se puede leer")
	_press("move_back")
	await _frames(2)
	_expect("???" in journal.detail_text() or "todavía" in journal.detail_text().to_lower() or journal.selected == 1, "Una pagina que falta no se puede leer todavia")
	_press("move_right")
	await _frames(2)
	_expect(journal.tab == 3, "D llega a la coleccion")
	_press("pause")
	await _frames(3)
	_expect(not journal.is_open and not paused and not _gs.ui_busy, "Esc cierra el diario y el juego sigue")
	_press("journal")
	await _frames(2)
	_press("journal")
	await _frames(2)
	_expect(not journal.is_open and not paused, "J tambien cierra el diario")


func _talk_to(npc_id: String) -> void:
	var npc: Npc = _world.villagers.npc(npc_id)
	_world._on_talk_requested(npc)
	await _frames(2)
	var guard := 0
	while _world.dialogue_box.is_active and guard < 40:
		if _world.dialogue_box.choices_visible():
			_world.dialogue_box.choose(0)
		else:
			_world.dialogue_box.advance()
			_world.dialogue_box.advance()
		await _frames(1)
		guard += 1


func _test_recetas_flow() -> void:
	var quests: QuestLog = _world.quests
	var tracker: QuestTracker = _world.quest_tracker
	for npc in _world.villagers.get_children():
		if npc is Npc:
			(npc as Npc).refresh_schedule(true)
	await _talk_to("marisol")
	_expect(_gs.has_flag("met_marisol"), "Primero Marisol se presenta")
	await _talk_to("marisol")
	_expect(_gs.has_flag("quest_recetas_start"), "Luego Marisol ofrece la mision de las recetas")
	quests.evaluate(_player.global_position)
	await _frames(2)
	_expect(quests.is_active("recetas"), "La mision de las recetas empieza")
	_expect(tracker.visible and tracker.objective_text() != "", "El seguimiento muestra la mision actual")
	var targets: Array[Vector2] = _world.quest_targets()
	_expect(targets.size() >= 2, "Los objetivos activos aparecen en el mapa (%d)" % targets.size())
	for item in ["mushroom", "watercress", "mint"]:
		_expect(await _pick("ingredient_" + item), "Lia recoge %s" % item)
	quests.evaluate(_player.global_position)
	_expect(_gs.has_flag("q:recetas:entregar"), "Con los ingredientes toca volver con Marisol")
	var cap := _player.lantern.max_oil
	await _talk_to("marisol")
	quests.evaluate(_player.global_position)
	await _frames(2)
	_expect(quests.is_done("recetas"), "Al entregarlos la mision se completa")
	_expect(_player.lantern.max_oil > cap, "La recompensa agranda el tanque de la linterna")
	_expect(_world.inventory.count("mint") == 0, "Los ingredientes se entregan")


func _test_whistle() -> void:
	var kiko: Kiko = _world.villagers.kiko
	kiko.wake()
	_world.inventory.add("whistle")
	var far := IslandData.ground_point(-120.0, 300.0) + Vector3.UP * 0.2
	_player.teleport(far, 0.0)
	await _physics(2)
	_press("whistle")
	await _physics(4)
	var gap := Vector2(kiko.global_position.x - far.x, kiko.global_position.z - far.z).length()
	_expect(gap < 4.0, "El silbato trae a Kiko junto a Lia (quedo a %.1f m)" % gap)


func _finish() -> void:
	if _failures.is_empty():
		print("OK test_quests: datos, misiones, inventario, objetos, linterna, diario, silbato y una mision completa")
		quit(0)
	else:
		for f in _failures:
			printerr("FAIL: " + f)
		quit(1)
