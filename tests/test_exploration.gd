extends SceneTree

## Pruebas de exploracion: nadar, escalar, planear y los miradores (CI).
## Uso: godot --headless --path . --script res://tests/test_exploration.gd
##
## 1. Nado: en la poza y en el mar Lia flota, nada, gasta resistencia al
##    nadar rapido y sale a la orilla. La corriente solo actua mar adentro.
## 2. Escalada: sin guantes no se sube; con guantes Lia escala, gasta
##    resistencia, sube al borde y se cae si se agota.
## 3. Planeo: con el velero cae despacio y avanza; aterriza al tocar suelo.
## 4. Accesos: la plataforma de las cascadas se escala y a la de la costa se
##    llega planeando desde el risco.
## 5. Acertijos: cada mirador tiene solucion, empieza sin resolver, la
##    compuerta corta el rayo y Kiko la abre desde la placa. Al encenderse da
##    su herramienta, despeja la bruma y avanza la mision de los miradores.
## 6. El faro de Ulises: tres engranajes y el faro se enciende de noche.

const ISLAND: String = "res://scenes/world/island.tscn"

var _world: Node3D
var _player: Player
var _failures: Array[String] = []
var _gs: Node


func _initialize() -> void:
	_gs = root.get_node("GameState")
	_gs.reset()
	_test_puzzle_data()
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
	await _test_swimming()
	await _test_ocean_current()
	await _test_climbing()
	await _test_gliding()
	await _test_lookouts()
	await _test_access()
	await _test_faro()
	_finish()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _physics(n: int) -> void:
	for i in n:
		await physics_frame


## Espera tiempo de fisica en segundos (independiente de los fps).
func _seconds(t: float) -> void:
	var steps := int(t * Engine.physics_ticks_per_second)
	for i in steps:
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


func _release_all() -> void:
	for a in ["move_forward", "move_back", "move_left", "move_right", "sprint", "jump"]:
		Input.action_release(a)


## Yaw para mirar desde a hacia b.
func _yaw_to(a: Vector3, b: Vector3) -> float:
	var d := b - a
	return atan2(-d.x, -d.z)


# --- 1. datos de los acertijos --------------------------------------------------------

func _test_puzzle_data() -> void:
	for id in LookoutData.ids():
		var def: Dictionary = LookoutData.LOOKOUTS[id]
		var gated := def.has("gate")
		var sol := LookoutData.trace(id, LookoutData.solution(id), true)
		_expect(sol.solved, "%s: la solucion lleva el rayo a la torre" % id)
		var start := LookoutData.trace(id, LookoutData.start_states(id), true)
		_expect(not start.solved, "%s: empieza sin resolver" % id)
		if gated:
			var closed := LookoutData.trace(id, LookoutData.solution(id), false)
			_expect(not closed.solved and closed.blocked, "%s: con la compuerta cerrada el rayo se corta" % id)
		# Nada se pisa en la grilla.
		var used := {def.source.cell: true, Vector2i.ZERO: true}
		for m in def.mirrors:
			_expect(not used.has(m.cell), "%s: un espejo se encima con otra pieza" % id)
			used[m.cell] = true
		for key in ["gate", "plate"]:
			if def.has(key):
				_expect(not used.has(def[key]), "%s: la %s se encima con otra pieza" % [id, key])
				used[def[key]] = true
	# Los tres miradores dan tres herramientas distintas.
	var tools := {}
	for id in LookoutData.ids():
		tools[LookoutData.LOOKOUTS[id].tool] = true
	_expect(tools.size() == 3 and tools.has("gloves") and tools.has("glider"), "Cada mirador da su herramienta")


# --- 2. nado -------------------------------------------------------------------------

func _test_swimming() -> void:
	var pond := IslandData.POND_CENTER
	_player.teleport(Vector3(pond.x, IslandData.POND_LEVEL - 0.5, pond.y), 0.0)
	await _seconds(1.0)
	_expect(_player.is_swimming(), "En la poza Lia nada")
	var y := _player.global_position.y
	_expect(absf(y - (IslandData.POND_LEVEL - _player.float_depth)) < 0.4, "Lia flota en la superficie (pies a %.2f)" % y)
	# Nada hacia adelante.
	var start := _player.global_position
	Input.action_press("move_forward")
	await _seconds(1.0)
	var moved := Vector2(_player.global_position.x - start.x, _player.global_position.z - start.z).length()
	_expect(moved > 2.0 and moved < 4.0, "Nadar es mas lento que caminar (%.1f m en 1 s)" % moved)
	_expect(_player.is_swimming(), "Sigue nadando en medio de la poza")
	# Nadar rapido gasta resistencia.
	var stamina := _player.stamina
	Input.action_press("sprint")
	await _seconds(1.0)
	Input.action_release("sprint")
	_expect(_player.stamina < stamina - 8.0, "Nadar rapido gasta resistencia")
	Input.action_release("move_forward")
	# Sale a la orilla del mar y vuelve a caminar.
	var a := 0.9
	var edge := IslandData.coast_radius(a)
	var sea := Vector2(cos(a), sin(a)) * (edge + 40.0)
	var land := Vector2(cos(a), sin(a)) * (edge - 30.0)
	_player.teleport(Vector3(sea.x, -0.5, sea.y), _yaw_to(Vector3(sea.x, 0, sea.y), Vector3(land.x, 0, land.y)))
	await _seconds(0.6)
	_expect(_player.is_swimming(), "En el mar cerca de la costa Lia nada")
	Input.action_press("move_forward")
	var guard := 0.0
	while _player.is_swimming() and guard < 20.0:
		await _seconds(0.25)
		guard += 0.25
	await _seconds(1.5)
	Input.action_release("move_forward")
	_expect(not _player.is_swimming() and _player.global_position.y > IslandData.SEA_LEVEL, "Nadando hacia la playa Lia sale caminando")
	_player.refill_stamina()


func _test_ocean_current() -> void:
	var guard: OceanGuard = _world.ocean_guard
	var a := 2.0
	var edge := IslandData.coast_radius(a)
	var near := Vector2(cos(a), sin(a)) * (edge + 25.0)
	_expect(not guard.too_far(Vector3(near.x, 0, near.y)), "Cerca de la costa no hay corriente")
	var far := Vector2(cos(a), sin(a)) * minf(edge + 70.0, 595.0)
	_expect(guard.too_far(Vector3(far.x, 0, far.y)), "Mar adentro la corriente devuelve a Lia")


# --- 3. escalada ---------------------------------------------------------------------

func _approach_rock(body: StaticBody3D, side: Vector3) -> void:
	var box: BoxShape3D = (body.get_child(0) as CollisionShape3D).shape
	var c := body.global_position
	var foot := c + side * (box.size.x * 0.5 + 1.0)
	var ground := IslandData.height_at(foot.x, foot.z)
	var p := Vector3(foot.x, ground + 0.2, foot.z)
	_player.teleport(p, _yaw_to(p, Vector3(c.x, p.y, c.z)))
	await _seconds(0.3)


func _test_climbing() -> void:
	var rock: StaticBody3D = _world.climb_rocks.bodies["practice_pueblo"]
	var top := ClimbRocks.top_point("practice_pueblo")
	_player.can_climb = false
	await _approach_rock(rock, Vector3.LEFT)
	Input.action_press("move_forward")
	await _seconds(1.0)
	_expect(not _player.is_climbing(), "Sin guantes Lia no escala")
	Input.action_release("move_forward")
	_player.can_climb = true
	await _approach_rock(rock, Vector3.LEFT)
	Input.action_press("move_forward")
	await _seconds(0.6)
	_expect(_player.is_climbing(), "Con guantes Lia se agarra de la roca")
	_expect(_world.status_hud.stamina_visible(), "Al escalar se ve la resistencia")
	var guard := 0.0
	var lowest := _player.stamina
	while _player.is_climbing() and guard < 8.0:
		await _seconds(0.25)
		guard += 0.25
		lowest = minf(lowest, _player.stamina)
	Input.action_release("move_forward")
	await _seconds(0.5)
	_expect(not _player.is_climbing() and _player.is_on_floor() and absf(_player.global_position.y - top.y) < 0.6, "Lia sube al borde de la roca (y %.1f, cima %.1f)" % [_player.global_position.y, top.y])
	_expect(lowest < _player.max_stamina - 5.0, "Escalar gasta resistencia")
	# Agotada, se suelta.
	await _approach_rock(rock, Vector3.RIGHT)
	_player.stamina = 4.0
	Input.action_press("move_forward")
	await _seconds(0.5)
	Input.action_release("move_forward")
	Input.action_press("move_left")
	await _seconds(2.0)
	Input.action_release("move_left")
	_expect(not _player.is_climbing(), "Sin resistencia Lia se suelta de la pared")
	_player.refill_stamina()


# --- 4. planeo -----------------------------------------------------------------------

func _test_gliding() -> void:
	var p := IslandData.ground_point(-120.0, 300.0)
	_player.can_glide = false
	_player.teleport(p + Vector3.UP * 20.0, 0.0)
	await _seconds(0.3)
	_press("jump")
	await _seconds(0.3)
	_expect(not _player.is_gliding(), "Sin velero Lia no planea")
	_player.can_glide = true
	_player.teleport(p + Vector3.UP * 25.0, 0.0)
	await _seconds(0.4)
	_press("jump")
	await _seconds(0.2)
	_expect(_player.is_gliding(), "Con el velero, Espacio en el aire abre la vela")
	Input.action_press("move_forward")
	await _seconds(1.5)
	_expect(_player.velocity.y >= -_player.glide_sink - 0.05, "Planeando cae despacio (%.1f m/s)" % _player.velocity.y)
	_expect(_player.horizontal_speed() > _player.glide_speed * 0.7, "Planeando avanza rapido (%.1f m/s)" % _player.horizontal_speed())
	var guard := 0.0
	while _player.is_gliding() and guard < 20.0:
		await _seconds(0.25)
		guard += 0.25
	Input.action_release("move_forward")
	_expect(not _player.is_gliding(), "Al tocar el suelo se cierra la vela")
	# Espacio otra vez cierra la vela en el aire.
	_player.teleport(p + Vector3.UP * 25.0, 0.0)
	await _seconds(0.4)
	_press("jump")
	await _seconds(0.2)
	_press("jump")
	await _seconds(0.2)
	_expect(not _player.is_gliding() and _player.velocity.y < -_player.glide_sink, "Espacio otra vez cierra la vela")
	await _seconds(3.0)


# --- 5. miradores --------------------------------------------------------------------

func _solve(id: String) -> void:
	var puzzle: LightPuzzle = _world.lookouts.puzzle(id)
	var def: Dictionary = LookoutData.LOOKOUTS[id]
	var kiko: Kiko = _world.villagers.kiko
	# Lia sube a la plataforma y enciende el brasero con E.
	var src := LookoutData.cell_point(id, def.source.cell)
	var stand := src + Vector3(-1.6, 0.3, 0.0)
	_player.teleport(stand, _yaw_to(stand, src))
	await _seconds(0.3)
	_press("interact")
	await _frames(3)
	_expect(puzzle.source_lit, "%s: E enciende el brasero" % id)
	_expect(puzzle.beam_points().size() >= 2, "%s: se ve el rayo" % id)
	_expect(not puzzle.is_solved, "%s: con los espejos al inicio no se enciende" % id)
	# Un espejo se gira con E.
	var m0: Dictionary = def.mirrors[0]
	var mp := LookoutData.cell_point(id, m0.cell)
	var stand_m := mp + Vector3(0.0, 0.3, 1.6)
	_player.teleport(stand_m, _yaw_to(stand_m, mp))
	await _seconds(0.3)
	var before: int = puzzle.mirror_states[0]
	_press("interact")
	await _frames(3)
	_expect(puzzle.mirror_states[0] != before, "%s: E gira el espejo" % id)
	var sol := LookoutData.solution(id)
	for k in sol.size():
		if int(puzzle.mirror_states[k]) != int(sol[k]):
			puzzle.toggle_mirror(k)
	if puzzle.has_gate():
		_expect(not puzzle.is_solved and puzzle.last_trace.blocked, "%s: la compuerta corta el rayo" % id)
		var pp := puzzle.plate_point()
		var stand_p := pp + Vector3(1.6, 0.1, 0.0)
		_player.teleport(stand_p, _yaw_to(stand_p, pp))
		await _seconds(0.3)
		_press("interact")
		await _frames(3)
		_expect(kiko.hold_point != null or puzzle.gate_open, "%s: Kiko va a la placa" % id)
		await _seconds(2.0)
		_expect(puzzle.is_solved, "%s: con Kiko en la placa la compuerta baja y el rayo llega" % id)
		_expect(kiko.hold_point == null, "%s: al encenderse Kiko vuelve con Lia" % id)
	_expect(puzzle.is_solved and _gs.has_flag("lit_" + id), "%s: el mirador queda encendido" % id)


func _test_lookouts() -> void:
	var kiko: Kiko = _world.villagers.kiko
	kiko.wake()
	_player.can_climb = false
	_player.can_glide = false
	_gs.set_flag("met_marisol")
	_gs.set_flag("taller_visited")
	_gs.set_flag("met_ulises")
	_gs.set_flag("kiko_awake")
	var lb: Vector2 = IslandData.LANDMARKS.lookout_bosque
	_world.quests.evaluate(Vector3(lb.x, 0, lb.y))
	await _frames(2)
	_expect(_world.quests.is_active("miradores"), "Al terminar la llegada empieza la mision de los miradores")
	var targets: Array[Vector2] = _world.quest_targets()
	var lookout_targets := 0
	for t in targets:
		for id in LookoutData.ids():
			if t.distance_to(LookoutData.center(id)) < 1.0:
				lookout_targets += 1
	_expect(lookout_targets == 3, "Los tres miradores aparecen en el mapa (%d)" % lookout_targets)
	await _solve("lookout_bosque")
	_expect(_world.inventory.has("gloves") and _player.can_climb, "El mirador del bosque da los guantes")
	var bosque: Dictionary = IslandData.zone_by_id("bosque")
	_world.day_night.set_time(23.0)
	await _frames(3)
	var c: Vector2 = bosque.center
	_expect(not _world.mist.is_in_mist(Vector3(c.x + 60.0, 10.0, c.y)), "La bruma del bosque se retira para siempre")
	_world.day_night.set_time(10.0)
	await _solve("lookout_cascadas")
	_expect(_world.inventory.has("glider") and _player.can_glide, "El de las cascadas da el velero")
	await _solve("lookout_costa")
	_expect(_world.inventory.has("lens"), "El de la costa da la lente")
	_world.quests.evaluate(_player.global_position)
	_expect(_world.quests.is_done("miradores") and _gs.has_flag("act2_done"), "Con los tres encendidos se completa la mision")


func _test_access() -> void:
	# La plataforma de las cascadas se escala.
	var id := "lookout_cascadas"
	var c := LookoutData.center(id)
	var top := LookoutData.top_height(id)
	var start := IslandData.ground_point(c.x, c.y - LookoutData.HALF - 1.2) + Vector3.UP * 0.2
	_player.teleport(start, _yaw_to(start, Vector3(c.x, start.y, c.y)))
	await _seconds(0.3)
	Input.action_press("move_forward")
	var guard := 0.0
	while _player.global_position.y < top - 0.5 and guard < 10.0:
		await _seconds(0.25)
		guard += 0.25
	await _seconds(0.5)
	Input.action_release("move_forward")
	_expect(absf(_player.global_position.y - top) < 0.8, "Lia sube escalando a la plataforma de las cascadas (y %.1f, arriba %.1f)" % [_player.global_position.y, top])
	_player.refill_stamina()
	# Al de la costa se llega planeando desde el risco.
	var costa := LookoutData.center("lookout_costa")
	var cliff := LookoutData.cliff_center()
	var half: float = LookoutData.COSTA_CLIFF.half
	var dir := (costa - cliff).normalized()
	var edge := cliff + dir * (half - 0.8)
	var launch := Vector3(edge.x, LookoutData.cliff_top() + 0.1, edge.y)
	_player.teleport(launch, _yaw_to(launch, Vector3(costa.x, launch.y, costa.y)))
	await _seconds(0.3)
	Input.action_press("move_forward")
	await _seconds(0.25)
	_press("jump")
	await _seconds(0.35)
	_press("jump")
	guard = 0.0
	while not _player.is_on_floor() and guard < 10.0:
		await _seconds(0.1)
		guard += 0.1
	Input.action_release("move_forward")
	var costa_top := LookoutData.top_height("lookout_costa")
	var pos := _player.global_position
	var on_platform := absf(pos.x - costa.x) < LookoutData.HALF and absf(pos.z - costa.y) < LookoutData.HALF and absf(pos.y - costa_top) < 0.8
	_expect(on_platform, "Planeando desde el risco Lia llega al mirador de la costa (%s)" % str(pos))
	await _seconds(1.0)


func _test_faro() -> void:
	_gs.set_flag("quest_faro_start")
	_world.quests.evaluate(_player.global_position)
	_expect(_world.quests.is_active("faro"), "Ulises da la mision del faro")
	var targets: Array[Vector2] = _world.quest_targets()
	_expect(targets.size() >= 3, "Los engranajes aparecen en el mapa")
	var col: Collectibles = _world.collectibles
	for gid in ["gear_llanos", "gear_bosque", "gear_islet"]:
		var g: Pickup = col.pickups.get(gid)
		_expect(g != null, "Existe %s" % gid)
		if g == null:
			continue
		var at := g.global_position
		_player.teleport(at + Vector3(0.0, 0.3, 1.5), _yaw_to(at + Vector3(0, 0, 1.5), at))
		await _seconds(0.3)
		_press("interact")
		await _frames(3)
		_expect(not col.pickups.has(gid), "Lia recoge %s" % gid)
	_world.quests.evaluate(_player.global_position)
	_expect(_gs.has_flag("q:faro:entregar"), "Con los tres engranajes toca volver con Ulises")
	_gs.set_flag("quest_faro_done")
	_world.quests.evaluate(_player.global_position)
	_expect(_world.quests.is_done("faro") and _gs.has_flag("faro_lit"), "Al entregarlos el faro se repara")
	_expect(_world.inventory.count("faro_gear") == 0, "Los engranajes quedan en el faro")
	_world.day_night.set_time(22.0)
	await _frames(5)
	_world._on_night_started()
	_expect(_world.props.lighthouse_beam.visible, "De noche el faro gira su luz")


func _finish() -> void:
	_release_all()
	if _failures.is_empty():
		print("OK test_exploration: nado, corriente, escalada, planeo, miradores, accesos y el faro")
		quit(0)
	else:
		for f in _failures:
			printerr("FAIL: " + f)
		quit(1)
