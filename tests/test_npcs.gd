extends SceneTree

## Pruebas de interaccion, dialogos, habitantes y Kiko (se ejecutan en CI).
## Uso: godot --headless --path . --script res://tests/test_npcs.gd
##
## 1. Los dialogos: el archivo de datos es valido y cada personaje tiene una
##    conversacion de siempre; las condiciones eligen la conversacion correcta.
## 2. Los habitantes: estan todos, sus horarios cubren las 24 horas, se ubican
##    segun la hora, se meten a su casa de noche y caminan por la navegacion.
## 3. Hablar: el aviso aparece al acercarse de frente, E abre el dialogo, Lia
##    no se mueve mientras habla, el texto se escribe letra por letra, las
##    opciones guardan banderas y al terminar todo vuelve a la normalidad.
## 4. Kiko: despierta al hablarle, sigue a Lia y reaparece si se queda atras.

const ISLAND: String = "res://scenes/world/island.tscn"

var _world: Node3D
var _player: Player
var _villagers: Villagers
var _cycle: DayNight
var _dialogue: DialogueBox
var _failures: Array[String] = []
## El autoload GameState (en un script de SceneTree se toma del arbol).
var _gs: Node


func _initialize() -> void:
	_gs = root.get_node("GameState")
	_gs.reset()
	_test_dialogue_data()
	_world = load(ISLAND).instantiate()
	_world.cinematics_enabled = false
	_world.autosave_enabled = false
	root.add_child(_world)
	current_scene = _world
	_run()


func _run() -> void:
	await _frames(10)
	_player = _world.player
	_villagers = _world.villagers
	_cycle = _world.day_night
	_dialogue = _world.dialogue_box
	_cycle.frozen = true
	_cycle.set_time(10.0)
	var waited := 0
	while not _villagers.navigation_baked and waited < 3000:
		await process_frame
		waited += 1
	_expect(_villagers.navigation_baked, "La navegacion del pueblo termina de calcularse")
	_test_roster()
	await _test_schedules()
	await _test_navigation_walk()
	await _test_talking()
	await _test_kiko()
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


func _test_dialogue_data() -> void:
	var data := DialogueLibrary.data()
	_expect(not data.is_empty(), "El archivo de dialogos se lee como JSON")
	for id in Villagers.ROSTER.keys() + ["kiko"]:
		var convos: Array = data.get(id, [])
		_expect(not convos.is_empty(), "%s tiene dialogos" % id)
		if convos.is_empty():
			continue
		_expect(not convos.back().has("if"), "La ultima conversacion de %s es la de siempre (sin condiciones)" % id)
		for convo in convos:
			for line in convo.get("lines", []):
				if (line as Array).size() != 2 or str(line[1]).strip_edges() == "":
					_failures.append("Una linea de %s esta mal formada" % id)
	_gs.reset()
	_expect(DialogueLibrary.pick("marisol", false).id == "intro", "La primera vez Marisol se presenta")
	_expect(DialogueLibrary.pick("marisol", true).id == "intro", "La presentacion va primero aunque sea de noche")
	_gs.set_flag("met_marisol")
	_expect(DialogueLibrary.pick("marisol", true).id == "night", "De noche Marisol dice otra cosa")
	_expect(DialogueLibrary.pick("marisol", false).id == "recetas_offer", "Despues de conocerla, de dia, ofrece la mision de las recetas")
	_gs.set_flag("quest_recetas_start")
	_expect(DialogueLibrary.pick("marisol", false).id == "default", "Con la mision aceptada, de dia, dice lo de siempre")
	_gs.set_flag("kiko_awake")
	_expect(DialogueLibrary.pick("marisol", false).id == "kiko", "Con Kiko despierto, Marisol lo comenta")
	_gs.reset()


func _test_roster() -> void:
	for id in Villagers.ROSTER:
		var npc := _villagers.npc(id)
		_expect(npc != null, "Existe %s" % id)
		if npc == null:
			continue
		for hour in 24:
			if npc.entry_for(hour + 0.5).is_empty():
				_failures.append("El horario de %s no cubre las %d:30" % [id, hour])
				break
		for entry in npc.schedule:
			_expect(_villagers.anchors.has(entry.anchor), "El lugar %s de %s existe" % [entry.anchor, id])
	_expect(_villagers.kiko != null, "Kiko existe")


func _test_schedules() -> void:
	var marisol := _villagers.npc("marisol")
	_expect(not marisol.is_home and marisol.visible, "De dia Marisol esta afuera")
	_expect(marisol.global_position.distance_to(_villagers.anchors.posada_porch) < 1.5, "De dia Marisol atiende junto a la puerta de la posada")
	var rosa := _villagers.npc("rosa")
	_expect(rosa.global_position.distance_to(_villagers.anchors.dock_end) < 1.5, "Rosa esta al final del muelle")
	# De noche se meten a su casa.
	_cycle.set_time(22.5)
	for npc in _villagers.npcs.values():
		(npc as Npc).refresh_schedule(true)
	await _frames(2)
	_expect(marisol.is_home and not marisol.visible, "De noche Marisol entra a la posada")
	var beto := _villagers.npc("beto")
	_expect(beto.is_home, "De noche Beto esta en su casa")
	_expect(not marisol.can_talk(), "Dentro de su casa no se puede hablar con ella")
	# Al amanecer salen otra vez.
	_cycle.set_time(10.0)
	for npc in _villagers.npcs.values():
		(npc as Npc).refresh_schedule(true)
	await _frames(2)
	_expect(not marisol.is_home and marisol.visible, "De dia Marisol vuelve a salir")


func _test_navigation_walk() -> void:
	# Beto camina de la plaza a la puerta de la posada a mediodia, esquivando lo que haya.
	var beto := _villagers.npc("beto")
	_cycle.set_time(11.9)
	beto.refresh_schedule(true)
	await _physics(5)
	_cycle.set_time(12.1)
	var target: Vector3 = _villagers.anchors.posada_door
	var start_d := beto.global_position.distance_to(target)
	var arrived := false
	for i in 60 * 40:
		await physics_frame
		if Vector2(beto.global_position.x - target.x, beto.global_position.z - target.z).length() < 1.2:
			arrived = true
			break
	_expect(start_d > 5.0, "Beto empieza lejos de la posada (%.1f m)" % start_d)
	_expect(arrived, "Beto llega caminando a la posada a mediodia (quedo a %.1f m)" % beto.global_position.distance_to(target))
	_cycle.set_time(10.0)


func _test_talking() -> void:
	var marisol := _villagers.npc("marisol")
	var interactor: Interactor = _world.interactor
	var prompt: Label = _world.interact_prompt
	# Todos a su lugar de las 10:00 (Beto quedo en la posada en la prueba anterior).
	for npc in _villagers.npcs.values():
		(npc as Npc).refresh_schedule(true)
	await _physics(2)
	var door: Vector3 = marisol.global_position
	# Lia queda 2 m al oeste de Marisol. Mirar a -X (yaw PI/2) es darle la
	# espalda; mirar a +X (yaw -PI/2) es mirarla de frente.
	_player.teleport(door + Vector3(-2.0, 0.2, 0.0), PI / 2.0)
	await _physics(6)
	_expect(interactor.focused == null, "De espaldas a Marisol no aparece el aviso para hablar")
	_player.teleport(door + Vector3(-2.0, 0.2, 0.0), -PI / 2.0)
	await _physics(6)
	_expect(interactor.focused != null and prompt.visible, "De frente a Marisol aparece el aviso")
	_expect(prompt.text.contains("Hablar con Marisol"), "El aviso dice Hablar con Marisol (%s)" % prompt.text)
	_press("interact")
	await _frames(3)
	_expect(_dialogue.is_active, "E abre el dialogo")
	_expect(not _player.input_enabled and _gs.ui_busy, "Mientras habla, Lia no recibe controles")
	_expect(marisol.is_talking, "Marisol queda conversando")
	_expect(_dialogue.current_speaker() == "Marisol", "Habla Marisol primero")
	_expect(_dialogue.is_typing() and _dialogue.visible_text().length() < _dialogue.current_text().length(), "El texto aparece letra por letra")
	var start := _player.global_position
	Input.action_press("move_forward")
	await _physics(20)
	Input.action_release("move_forward")
	_expect(_player.global_position.distance_to(start) < 0.05, "Lia no camina durante el dialogo")
	# El mapa no se abre durante un dialogo.
	_press("open_map")
	await _frames(2)
	_expect(not _world.map_screen.is_open, "El mapa no se abre durante un dialogo")
	# E completa la linea si se esta escribiendo, y avanza si ya termino.
	var line_text := _dialogue.current_text()
	_press("interact")
	await _frames(2)
	_expect(not _dialogue.is_typing() and _dialogue.current_text() == line_text, "E completa la linea que se esta escribiendo")
	var guard := 0
	while not _dialogue.choices_visible() and guard < 20:
		_dialogue.advance()
		_dialogue.advance()
		await _frames(1)
		guard += 1
	_expect(_dialogue.choices_visible(), "Despues de las lineas aparecen opciones")
	var marisol_convo: Dictionary = DialogueLibrary.data().marisol[0]
	_dialogue.choose(0)
	await _frames(1)
	_expect(_gs.has_flag(marisol_convo.choices[0].set_flag), "Elegir una opcion guarda su bandera")
	guard = 0
	while _dialogue.is_active and guard < 20:
		_dialogue.advance()
		_dialogue.advance()
		await _frames(1)
		guard += 1
	_expect(not _dialogue.is_active, "El dialogo termina")
	_expect(_gs.has_flag("met_marisol"), "Al terminar queda guardado que Lia conocio a Marisol")
	_expect(_player.input_enabled and not _gs.ui_busy, "Al terminar Lia recupera los controles")
	_expect(not marisol.is_talking, "Marisol deja de conversar")
	# Mientras hablaba, Marisol miraba a Lia.
	var to_player := _player.global_position - marisol.global_position
	var yaw := atan2(-to_player.x, -to_player.z)
	_expect(absf(angle_difference(marisol.facing_yaw(), yaw)) < 0.5, "Marisol mira a Lia al hablar")
	# La segunda vez la conversacion es otra.
	await _physics(4)
	_press("interact")
	await _frames(3)
	_expect(_dialogue.is_active and _dialogue.lines_shown == 1, "Se puede volver a hablar con Marisol")
	var guard2 := 0
	while _dialogue.is_active and guard2 < 10:
		_dialogue.advance()
		_dialogue.advance()
		await _frames(1)
		guard2 += 1
	_expect(not _dialogue.is_active, "La conversacion de siempre es corta y termina")


func _test_kiko() -> void:
	var kiko: Kiko = _villagers.kiko
	_expect(not kiko.is_awake, "Kiko empieza dormido")
	var spot := kiko.global_position
	_player.teleport(spot + Vector3(0, 0.2, 1.8), 0.0)
	await _physics(6)
	_press("interact")
	await _frames(3)
	_expect(_dialogue.is_active, "Se puede examinar la estatua de Kiko")
	var guard := 0
	while _dialogue.is_active and guard < 20:
		_dialogue.advance()
		_dialogue.advance()
		await _frames(1)
		guard += 1
	_expect(_gs.has_flag("kiko_awake") and kiko.is_awake, "Al examinarla, Kiko despierta")
	# Lia se aleja y Kiko la sigue.
	var dest := IslandData.ground_point(spot.x + 14.0, spot.z + 6.0) + Vector3.UP * 0.2
	_player.teleport(dest, 0.0)
	for i in 60 * 6:
		await physics_frame
	var gap := Vector2(kiko.global_position.x - dest.x, kiko.global_position.z - dest.z).length()
	_expect(gap < 4.5, "Kiko sigue a Lia (quedo a %.1f m)" % gap)
	# Si Lia se va muy lejos, Kiko reaparece junto a ella.
	var far := IslandData.ground_point(-120.0, 300.0) + Vector3.UP * 0.2
	_player.teleport(far, 0.0)
	await _physics(10)
	var gap2 := Vector2(kiko.global_position.x - far.x, kiko.global_position.z - far.z).length()
	_expect(gap2 < 4.0, "Kiko reaparece junto a Lia cuando se queda muy atras (quedo a %.1f m)" % gap2)


func _finish() -> void:
	Input.action_release("move_forward")
	if _failures.is_empty():
		print("OK test_npcs: dialogos, habitantes, horarios, navegacion, conversacion y Kiko")
		quit(0)
	else:
		for f in _failures:
			printerr("FAIL: " + f)
		quit(1)
