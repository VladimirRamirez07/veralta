extends SceneTree

## Pruebas de la historia: interiores, cinematicas y el final (CI).
## Uso: godot --headless --path . --script res://tests/test_story.gd
##
## 1. Interiores: entrar y salir de la posada, el taller y el faro por sus
##    puertas; Kiko espera afuera; la corriente y la bruma no actuan adentro.
## 2. La cama de la posada pasa la noche; de dia no deja dormir.
## 3. La libreta del taller avanza la mision de llegada.
## 4. La escalera del faro sube a la galeria y se puede bajar.
## 5. Cinematicas: se ven con franjas, Lia no se mueve y Esc las salta.
## 6. El acto 3: la bruma densa cierra el Pico hasta encender los miradores,
##    arriba esta Elias, el Corazon pide un mapa suficiente y llega el final.
## 7. La lente deja leer las inscripciones de los antiguos.

const ISLAND: String = "res://scenes/world/island.tscn"

var _world: Node3D
var _player: Player
var _failures: Array[String] = []
var _gs: Node


func _initialize() -> void:
	_gs = root.get_node("GameState")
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
	_world.villagers.kiko.wake()
	await _test_posada()
	await _test_taller()
	await _test_faro()
	await _test_cutscenes()
	await _test_barrier()
	await _test_heart_and_ending()
	await _test_inscriptions()
	_finish()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _seconds(t: float) -> void:
	var steps := int(t * Engine.physics_ticks_per_second)
	for i in steps:
		await physics_frame


## Espera tiempo real (para los fundidos de entrar y salir).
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


func _yaw_to(a: Vector3, b: Vector3) -> float:
	var d := b - a
	return atan2(-d.x, -d.z)


func _finish_dialogue() -> void:
	var box: DialogueBox = _world.dialogue_box
	var guard := 0
	while box.is_active and guard < 40:
		box.advance()
		box.advance()
		await _frames(1)
		guard += 1


## Lia frente a una puerta de afuera y E.
func _enter_by_door(id: String) -> void:
	var interiors: Interiors = _world.interiors
	var door: Vector3 = interiors.door_points[id]
	var out: Vector3 = interiors.outside[id] - door
	out.y = 0.0
	var stand := door + out.normalized() * 1.3
	stand.y = IslandData.height_at(stand.x, stand.z) + 0.1
	_player.teleport(stand, _yaw_to(stand, door))
	await _seconds(0.2)
	_press("interact")
	await _real(0.9)


## Lia frente a algo de un interior y E.
func _use_at(target: Vector3, from_offset: Vector3) -> void:
	var stand := target + from_offset
	stand.y = target.y
	_player.teleport(Vector3(stand.x, _player.global_position.y, stand.z), _yaw_to(stand, target))
	await _seconds(0.2)
	_press("interact")
	await _frames(3)


# --- 1 y 2. la posada --------------------------------------------------------------------

func _test_posada() -> void:
	var interiors: Interiors = _world.interiors
	var kiko: Kiko = _world.villagers.kiko
	for id in Interiors.ROOMS:
		_expect(interiors.outside.has(id) and interiors.inside.has(id), "Existe el interior %s" % id)
	await _enter_by_door("posada")
	_expect(interiors.current == "posada" and _player.in_interior, "E en la puerta entra a la posada")
	_expect(_player.global_position.y < Interiors.DEPTH + 2.0, "Lia queda dentro de la habitacion")
	await _seconds(1.0)
	_expect(_player.is_on_floor() and _player.global_position.y > Interiors.DEPTH - 0.5, "Adentro hay piso firme")
	_expect(interiors.current == "posada", "La corriente no saca a Lia del interior")
	_expect(kiko.hold_point != null, "Kiko espera afuera de la puerta")
	_world.day_night.set_time(23.0)
	await _frames(2)
	_expect(not _world.mist.is_in_mist(_player.global_position), "Adentro no hay bruma")
	# Dormir.
	var room := interiors.room_center("posada")
	var size: Vector3 = Interiors.ROOMS.posada.size
	var bed := room + Vector3(size.x * 0.5 - 1.4 - 1.4, 0.1, -size.z * 0.5 + 1.6 + 0.4)
	_player.lantern.oil = 5.0
	await _use_at(bed + Vector3(0, 0, 0), Vector3(-1.2, 0, 0))
	await _real(1.0)
	var hour: float = _world.day_night.time_of_day
	_expect(hour > 6.0 and hour < 7.0, "Dormir de noche pasa a la mañana (%.1f)" % hour)
	_expect(_player.lantern.oil >= _player.lantern.max_oil - 0.1, "Dormir llena la linterna")
	_world.day_night.set_time(10.0)
	await _use_at(bed, Vector3(-1.2, 0, 0))
	await _real(0.3)
	_expect(absf(_world.day_night.time_of_day - 10.0) < 0.2, "De día no se puede dormir")
	# Salir.
	var exit_point: Vector3 = interiors.inside.posada
	_player.teleport(exit_point, PI)
	await _seconds(0.2)
	_press("interact")
	await _real(0.9)
	_expect(interiors.current == "" and not _player.in_interior, "La puerta de adentro saca a Lia")
	var door: Vector3 = interiors.outside.posada
	_expect(_player.global_position.distance_to(door) < 2.0, "Lia sale por la puerta de la posada")
	_expect(kiko.hold_point == null, "Al salir Kiko vuelve con Lia")


# --- 3. el taller --------------------------------------------------------------------------

func _test_taller() -> void:
	var interiors: Interiors = _world.interiors
	_gs.set_flag("met_marisol")
	_world.quests.evaluate(_player.global_position)
	_expect(_gs.has_flag("q:llegada:taller"), "Después de Marisol toca ir al taller")
	await _enter_by_door("taller")
	_expect(interiors.current == "taller", "Se puede entrar al taller de Elías")
	var room := interiors.room_center("taller")
	var size: Vector3 = Interiors.ROOMS.taller.size
	var desk := room + Vector3(0, 0.1, -size.z * 0.5 + 1.2 + 1.2)
	await _use_at(desk, Vector3(0, 0, 1.0))
	_expect(_world.dialogue_box.is_active, "La libreta se lee con E")
	await _finish_dialogue()
	_expect(_gs.has_flag("taller_visited") and _world.inventory.has("notebook"), "Leer la libreta da la libreta")
	_world.quests.evaluate(_player.global_position)
	_expect(_gs.has_flag("q:llegada:ulises"), "La misión sigue con Ulises")
	await interiors.exit()
	await _real(0.2)


# --- 4. el faro ---------------------------------------------------------------------------

func _test_faro() -> void:
	var interiors: Interiors = _world.interiors
	# Ulises pasea frente al faro; de noche esta adentro y no tapa la puerta.
	_world.day_night.set_time(23.0)
	_world.villagers.npc("ulises").refresh_schedule(true)
	await _frames(2)
	await _enter_by_door("faro")
	_expect(interiors.current == "faro", "Se puede entrar al faro")
	var room := interiors.room_center("faro")
	var size: Vector3 = Interiors.ROOMS.faro.size
	var stairs := room + Vector3(size.x * 0.5 - 2.8, 0.1, -size.z * 0.5 + 2.4)
	await _use_at(stairs, Vector3(-1.0, 0, 1.0))
	await _real(0.9)
	_expect(interiors.current == "" and absf(_player.global_position.y - interiors.gallery_point.y) < 0.6, "La escalera sube a la galería del faro")
	await _seconds(1.5)
	_expect(_player.is_on_floor() and _player.global_position.y > interiors.gallery_point.y - 0.6, "En la galería Lía no se cae")
	var down: Vector3 = interiors.gallery_point + Vector3(0.6, 0.0, 0.0)
	_player.teleport(interiors.gallery_point + Vector3(-0.6, 0.05, 0.0), _yaw_to(interiors.gallery_point, down))
	await _seconds(0.2)
	_press("interact")
	await _real(0.9)
	_expect(interiors.current == "faro", "Desde la galería se baja al faro")
	await interiors.exit()
	_world.day_night.set_time(10.0)
	await _real(0.2)


# --- 5. cinematicas ------------------------------------------------------------------------

func _test_cutscenes() -> void:
	var story: Story = _world.story
	var cs: CutscenePlayer = _world.cutscenes
	story.cinematics_enabled = true
	_gs.clear_flag("intro_seen")
	story.intro()
	await _frames(5)
	_expect(cs.is_playing and cs.current == "llegada", "La cinemática de llegada empieza")
	_expect(not _player.input_enabled and _world.cinema.bars_shown(), "Durante la cinemática hay franjas y Lía no se mueve")
	_expect(cs.camera.current, "La cinemática usa su propia cámara")
	await _real(0.6)
	_press("pause")
	await _frames(5)
	_expect(not cs.is_playing and _player.input_enabled, "Esc salta la cinemática")
	_expect(_player.camera_rig.camera.current, "Al terminar vuelve la cámara de Lía")
	_expect(_gs.has_flag("intro_seen"), "La llegada queda vista")
	# Una cinematica con dialogo: al terminar una linea Lia sigue quieta.
	story.lookout_lit("lookout_bosque")
	await _frames(3)
	_expect(cs.is_playing, "Encender un mirador muestra su cinemática")
	var start := Time.get_ticks_msec()
	while cs.is_playing and Time.get_ticks_msec() - start < 15000:
		await _frames(1)
		if cs.is_playing:
			_expect(not _player.input_enabled, "Lía no se mueve durante la cinemática")
	_expect(not cs.is_playing and _player.input_enabled, "La cinemática del mirador termina sola")
	story.cinematics_enabled = false


# --- 6. acto 3 -----------------------------------------------------------------------------

func _walk_to_heart(from_radius: float) -> float:
	var heart: Vector2 = IslandData.LANDMARKS.heart
	var start := heart + Vector2(1, 0.2).normalized() * from_radius
	var p := IslandData.ground_point(start.x, start.y) + Vector3.UP * 0.3
	_player.teleport(p, _yaw_to(p, Vector3(heart.x, p.y, heart.y)))
	await _seconds(0.2)
	Input.action_press("move_forward")
	await _seconds(3.0)
	Input.action_release("move_forward")
	var q := _player.global_position
	return Vector2(q.x, q.z).distance_to(heart)


func _test_barrier() -> void:
	var story: Story = _world.story
	_expect(not story.barrier_open(), "Al principio una bruma densa cierra el Pico")
	var d := await _walk_to_heart(Story.BARRIER_RADIUS + 6.0)
	_expect(d > Story.BARRIER_RADIUS, "La bruma densa no deja pasar (quedó a %.1f m)" % d)
	for id in LookoutData.ids():
		_gs.set_flag("lit_" + id)
	_gs.set_flag("act1_done")
	_world.quests.evaluate(_player.global_position)
	await _frames(3)
	_expect(_gs.has_flag("act2_done"), "Con los tres miradores se completa el acto 2")
	_expect(story.barrier_open(), "Con los tres miradores la bruma del Pico se abre")
	await _frames(2)
	d = await _walk_to_heart(Story.BARRIER_RADIUS + 6.0)
	_expect(d < Story.BARRIER_RADIUS, "Ahora se puede subir al Pico (quedó a %.1f m)" % d)


func _test_heart_and_ending() -> void:
	var story: Story = _world.story
	_world.quests.evaluate(_player.global_position)
	_expect(_world.quests.is_active("corazon"), "Empieza la misión del Corazón")
	var heart: Node3D = _world.props.landmark_nodes.heart
	var h := heart.global_position
	var near := IslandData.ground_point(h.x + 14.0, h.z + 4.0) + Vector3.UP * 0.3
	_player.teleport(near, _yaw_to(near, h))
	await _frames(5)
	_expect(_gs.has_flag("elias_found") and story.elias.visible, "En el Corazón está Elías")
	_world.quests.evaluate(_player.global_position)
	_expect(_gs.has_flag("q:corazon:mapa"), "Ahora hay que mostrarle el mapa")
	# Con poco mapa, el Corazon no alcanza.
	_world.map_data.revealed.fill(0)
	_world.map_data.revealed_land = 0
	story.show_map()
	await _frames(2)
	_expect(not _gs.has_flag("game_complete") and _world.dialogue_box.is_active, "Con poco mapa Elías pide recorrer más")
	await _finish_dialogue()
	# Con la mitad de la isla dibujada, el final.
	var half := IslandData.SIZE * 0.5
	var x := -half
	while x < half:
		var z := -half
		while z < half:
			if x < 120.0:
				_world.map_data.reveal(x, z, 40.0)
			z += 40.0
		x += 40.0
	_expect(_world.map_data.explored_ratio() >= Story.MAP_NEEDED, "El mapa tiene suficiente (%.0f%%)" % (_world.map_data.explored_ratio() * 100.0))
	var stand := h + Vector3(2.6, 0.0, 0.0)
	_player.teleport(IslandData.ground_point(stand.x, stand.z) + Vector3.UP * 0.3, _yaw_to(stand, h))
	await _seconds(0.3)
	_press("interact")
	await _frames(5)
	_expect(_gs.has_flag("game_complete") and _gs.has_flag("map_shown"), "E en el Corazón con el mapa termina la historia")
	_world.quests.evaluate(_player.global_position)
	_expect(_world.quests.is_done("corazon"), "La misión del Corazón se completa")
	_expect(_world.mist.cleared_forever, "La bruma se va de toda la isla")
	_world.day_night.set_time(23.0)
	await _frames(2)
	var far: Vector2 = IslandData.LANDMARKS.windmill_1
	_expect(not _world.mist.is_in_mist(Vector3(far.x + 200.0, 5.0, far.y)), "Ni de noche vuelve la bruma")
	_expect(story.first_ship.visible, "Llega el primer barco")
	var dock: Vector3 = _world.villagers.anchors.dock_start
	_expect(_player.global_position.distance_to(dock) < 6.0, "Lía queda en el muelle")
	await _frames(5)
	var taller: Vector3 = _world.villagers.anchors.casa_1_door
	_world.day_night.set_time(10.0)
	story.elias.refresh_schedule(true)
	await _frames(3)
	_expect(story.elias.global_position.distance_to(taller) < 4.0, "Elías vuelve a su taller")
	var convo := DialogueLibrary.pick("elias", false)
	_expect(convo.get("id") == "after", "Elías tiene algo que decir después del final")
	_gs.set_flag("map_complete")
	_expect(DialogueLibrary.pick("elias", false).get("id") == "epilogue", "Con el mapa completo hay epílogo")


# --- 7. inscripciones ---------------------------------------------------------------------

func _test_inscriptions() -> void:
	var story: Story = _world.story
	_expect(story.inscriptions.size() == 4, "Hay cuatro inscripciones de los antiguos")
	story.read_inscription(0)
	await _frames(2)
	_expect(_world.dialogue_box.current_speaker() == "Lía", "Sin la lente Lía no entiende la escritura")
	await _finish_dialogue()
	_world.inventory.add("lens")
	story.read_inscription(0)
	await _frames(2)
	_expect(_world.dialogue_box.current_speaker() == "Inscripción", "Con la lente se lee la inscripción")
	await _finish_dialogue()
	_expect(_gs.has_flag("inscription_0"), "La inscripción leída queda marcada")


func _finish() -> void:
	Input.action_release("move_forward")
	if _failures.is_empty():
		print("OK test_story: interiores, cama, libreta, faro, cinemáticas, el Pico, Elías, el final e inscripciones")
		quit(0)
	else:
		for f in _failures:
			printerr("FAIL: " + f)
		quit(1)
