extends SceneTree

## Pruebas del guardado (CI).
## Uso: godot --headless --path . --script res://tests/test_save.gd
##
## 1. Guardar en una ranura escribe el estado completo y el resumen del menu.
## 2. Guardar dentro de un interior deja a Lia en la puerta de afuera.
## 3. Cargar en una isla nueva devuelve banderas, inventario, herramientas,
##    linterna, hora, posicion, mapa, misiones, objetos ya recogidos y
##    miradores encendidos.
## 4. El guardado automatico escribe la ranura 0 y no se repite seguido.
## 5. Un archivo danado no rompe nada: se ignora.

const ISLAND: String = "res://scenes/world/island.tscn"
const TEST_DIR: String = "user://test_saves"

var _world: Node3D
var _failures: Array[String] = []
var _gs: Node
var _saves: Node


func _initialize() -> void:
	_gs = root.get_node("GameState")
	_saves = root.get_node("SaveManager")
	_saves.save_dir = TEST_DIR
	for slot in range(0, 4):
		_saves.delete(slot)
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


func _new_world(autosave: bool = false) -> void:
	if _world:
		_world.queue_free()
		await _frames(2)
	_world = load(ISLAND).instantiate()
	_world.cinematics_enabled = false
	_world.autosave_enabled = autosave
	root.add_child(_world)
	current_scene = _world
	await _frames(8)


func _run() -> void:
	await _new_world()
	var player: Player = _world.player
	# --- una partida con avance ---
	_gs.set_flag("met_marisol")
	_gs.set_flag("taller_visited")
	_gs.set_flag("kiko_awake")
	_world.villagers.kiko.wake()
	_world.lookouts.puzzle("lookout_bosque").light_source()
	for k in LookoutData.solution("lookout_bosque").size():
		var p: LightPuzzle = _world.lookouts.puzzle("lookout_bosque")
		if int(p.mirror_states[k]) != int(LookoutData.solution("lookout_bosque")[k]):
			p.toggle_mirror(k)
	await _frames(2)
	_expect(_gs.has_flag("lit_lookout_bosque") and _world.inventory.has("gloves"), "Preparación: el mirador del bosque queda encendido")
	for k in 12:
		_world.inventory.add("echo")
	var max_oil := player.lantern.max_oil
	_expect(max_oil > Lantern.BASE_MAX_OIL, "Preparación: con 10 Ecos la linterna mejora")
	player.lantern.oil = 33.0
	_world.day_night.set_time(20.5)
	var spot := IslandData.ground_point(-150.0, 250.0) + Vector3.UP * 0.1
	player.teleport(spot, 1.2)
	await _frames(10)
	_world.map_data.reveal(200.0, 100.0, 60.0)
	_world.map_data.add_marker(MapData.MarkerType.DANGER, Vector2(210.0, 95.0))
	var col: Collectibles = _world.collectibles
	var page: Pickup = col.pickups["page_01"]
	page._on_interacted(player)
	await _frames(2)
	_world.quests.evaluate(player.global_position)
	var step_before: int = _world.quests.step("llegada")
	_world.playtime = 754.0
	# --- 1. guardar ---
	_expect(_world.save_to(1), "Se guarda en la ranura 1")
	_expect(FileAccess.file_exists(_saves.slot_path(1)), "Existe el archivo de la ranura 1")
	var info: Dictionary = _saves.info(1)
	_expect(info.exists and info.chapter != "" and info.zone != "", "La ranura tiene resumen (capítulo y zona)")
	_expect(absf(info.playtime - 754.0) < 1.0, "Se guarda el tiempo jugado")
	_expect(_saves.latest_slot() == 1, "La ranura 1 es la más reciente")
	_expect(_saves.format_playtime(754.0) == "12:34" and _saves.format_playtime(3725.0) == "1:02:05", "El tiempo jugado se muestra bien")
	# --- 2. dentro de un interior ---
	await _world.interiors.enter("posada")
	await _real(0.2)
	_expect(_world.save_to(2), "Se guarda adentro de la posada")
	var inside: Dictionary = _saves.read(2)
	var door: Vector3 = _world.interiors.outside.posada
	var saved_at := Vector3(float(inside.player.x), float(inside.player.y), float(inside.player.z))
	_expect(saved_at.distance_to(door) < 1.0, "Guardar adentro deja a Lía en la puerta de afuera")
	# --- 3. cargar en una isla nueva ---
	_gs.reset()
	_expect(_saves.begin_load(1), "Se prepara la carga de la ranura 1")
	_expect(_gs.has_flag("met_marisol") and _gs.has_flag("lit_lookout_bosque"), "Al cargar vuelven las banderas")
	await _new_world()
	player = _world.player
	_expect(_saves.pending.is_empty(), "La isla toma la partida pendiente")
	_expect(_world.inventory.count("echo") == 12 and _world.inventory.has("gloves"), "Vuelve el inventario")
	_expect(player.can_climb, "Vuelven las herramientas")
	_expect(is_equal_approx(player.lantern.max_oil, max_oil), "La linterna conserva su mejora (sin repetirla)")
	_expect(absf(player.lantern.oil - 33.0) < 0.5, "La linterna conserva su aceite")
	_expect(absf(_world.day_night.time_of_day - 20.5) < 0.1, "Vuelve la hora del día")
	_expect(player.global_position.distance_to(spot) < 1.5, "Lía aparece donde se guardó")
	_expect(_world.map_data.is_revealed(200.0, 100.0), "Vuelve lo dibujado en el mapa")
	_expect(_world.map_data.markers.size() == 1, "Vuelven los marcadores del mapa")
	_expect(_world.quests.step("llegada") == step_before, "Vuelve el avance de las misiones")
	_expect(not _world.collectibles.pickups.has("page_01"), "Lo ya recogido no vuelve a aparecer")
	_expect(_world.lookouts.puzzle("lookout_bosque").is_solved, "El mirador sigue encendido")
	_expect(_world.villagers.kiko.is_awake, "Kiko sigue despierto")
	_expect(absf(_world.playtime - 754.0) < 2.0, "Sigue contando el tiempo jugado")
	# --- 4. guardado automatico ---
	_world.autosave_enabled = true
	var autosaves := [0]
	_world.autosaved.connect(func() -> void: autosaves[0] += 1)
	_world.autosave(0.0)
	_expect(_saves.exists(0), "El guardado automático escribe la ranura 0")
	_world.autosave(45.0)
	_expect(autosaves[0] == 1, "El guardado automático no se repite seguido")
	_world.day_night.set_time(21.0)
	await _world.story.sleep()
	_expect(autosaves[0] == 2, "Dormir guarda la partida")
	_world.autosave_enabled = false
	# --- 5. archivo danado ---
	var f := FileAccess.open(_saves.slot_path(3), FileAccess.WRITE)
	f.store_string("{esto no es json")
	f.close()
	_expect(not _saves.info(3).exists, "Un archivo dañado se ve como ranura vacía")
	_expect(not _saves.begin_load(3), "Un archivo dañado no se carga")
	_saves.delete(3)
	_saves.delete(2)
	_saves.delete(1)
	_saves.delete(0)
	_finish()


func _finish() -> void:
	if _failures.is_empty():
		print("OK test_save: guardar, interiores, cargar, guardado automático y archivos dañados")
		quit(0)
	else:
		for f in _failures:
			printerr("FAIL: " + f)
		quit(1)
