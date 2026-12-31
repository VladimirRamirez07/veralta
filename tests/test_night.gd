extends SceneTree

## Pruebas del dia y la noche, la linterna, la bruma y las Sombras (en CI).
## Uso: godot --headless --path . --script res://tests/test_night.gd
##
## 1. El reloj: 13 minutos reales de dia, 7 de noche, sol, senales y formato.
## 2. Los faroles se encienden de noche.
## 3. La linterna: encender, gastar aceite, apagarse al vaciarse y recargar.
## 4. El mapa solo se dibuja de noche con la linterna, y en un radio menor.
## 5. La regla de la bruma, las Sombras (aparecen, empujan hacia lo mapeado, se
##    disuelven con la luz, fuera de la bruma y al amanecer) y el indicador.

const ISLAND: String = "res://scenes/world/island.tscn"

var _world: Node3D
var _cycle: DayNight
var _player: Player
var _lantern: Lantern
var _failures: Array[String] = []
var _nights: int = 0
var _days: int = 0
var _hours: int = 0


func _initialize() -> void:
	_world = load(ISLAND).instantiate()
	_world.cinematics_enabled = false
	_world.autosave_enabled = false
	root.add_child(_world)
	current_scene = _world
	_run()


func _run() -> void:
	# Las referencias de la isla existen cuando su _ready ya corrio.
	await _frames(10)
	_cycle = _world.day_night
	_player = _world.player
	_lantern = _player.lantern
	_cycle.frozen = true
	_cycle.night_started.connect(func() -> void: _nights += 1)
	_cycle.day_started.connect(func() -> void: _days += 1)
	_cycle.hour_changed.connect(func(_h: int) -> void: _hours += 1)
	_test_clock()
	await _test_lamps()
	await _test_lantern()
	await _test_map_rules()
	await _test_mist_and_shadows()
	_finish()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)


## Un punto lejos del pueblo, todavia sin dibujar en el mapa.
func _unexplored_point() -> Vector3:
	return IslandData.ground_point(-200.0, -120.0) + Vector3.UP * 0.2


func _test_clock() -> void:
	_cycle.set_time(DayNight.DAY_START)
	for i in 13 * 60:
		_cycle.advance_real_seconds(1.0)
	_expect(absf(_cycle.time_of_day - DayNight.NIGHT_START) < 0.05, "El dia dura 13 minutos reales (llego a %.2f h)" % _cycle.time_of_day)
	for i in 7 * 60:
		_cycle.advance_real_seconds(1.0)
	_expect(absf(_cycle.time_of_day - DayNight.DAY_START) < 0.05, "La noche dura 7 minutos reales (llego a %.2f h)" % _cycle.time_of_day)
	_expect(_nights >= 1 and _days >= 1, "Se avisa cuando empieza la noche y cuando amanece")
	_expect(_hours >= 24, "Se avisa cada cambio de hora (%d)" % _hours)
	_cycle.set_time(12.0)
	_expect(_cycle.sun_elevation_deg() > 50.0 and _cycle.daylight() > 0.99, "A mediodia el sol esta alto")
	_expect(not _cycle.is_night() and _cycle.night_factor() < 0.01, "A mediodia no es de noche")
	_cycle.set_time(0.5)
	_expect(_cycle.sun_elevation_deg() < -20.0 and _cycle.daylight() < 0.01, "A medianoche el sol esta bajo el horizonte")
	_expect(_cycle.is_night() and _cycle.night_factor() > 0.99, "A medianoche es de noche cerrada")
	_cycle.set_time(7.0 + 5.0 / 60.0)
	_expect(_cycle.clock_text() == "07:05", "La hora se muestra como 07:05 (fue %s)" % _cycle.clock_text())


func _test_lamps() -> void:
	var props: IslandProps = _world.props
	_expect(props.lamp_lights.size() == IslandData.LAMPS.size(), "Hay un farol por cada punto de LAMPS")
	_cycle.set_time(12.0)
	await _frames(2)
	_expect(not props.lamp_lights[0].visible, "De dia los faroles estan apagados")
	_cycle.set_time(21.0)
	await _frames(2)
	var all_on := true
	for light in props.lamp_lights:
		all_on = all_on and light.visible
	_expect(all_on, "De noche todos los faroles se encienden")
	_expect((_world._environment as Environment).volumetric_fog_enabled, "De noche se calcula la niebla volumetrica")
	_cycle.set_time(12.0)
	await _frames(2)
	_expect(not (_world._environment as Environment).volumetric_fog_enabled, "De dia la niebla volumetrica esta apagada")


func _test_lantern() -> void:
	_player.teleport(_unexplored_point(), 0.0)
	await _frames(5)
	_expect(not _lantern.is_on, "La linterna empieza apagada")
	var ev := InputEventAction.new()
	ev.action = "lantern"
	ev.pressed = true
	Input.parse_input_event(ev)
	await _frames(2)
	_expect(_lantern.is_on, "F enciende la linterna")
	_lantern.oil = 50.0
	_lantern._process(10.0)
	_expect(absf(_lantern.oil - (50.0 - Lantern.BURN_RATE * 10.0)) < 0.01, "Encendida gasta aceite")
	var ran_out := [false]
	_lantern.ran_out.connect(func() -> void: ran_out[0] = true, CONNECT_ONE_SHOT)
	_lantern.oil = 0.2
	_lantern._process(1.0)
	_expect(not _lantern.is_on and ran_out[0], "Al vaciarse se apaga sola y avisa")
	_lantern.set_on(true)
	_expect(not _lantern.is_on, "Sin aceite no se puede encender")
	# Junto a un farol se recarga.
	var lamp: Vector2 = IslandData.LAMPS[5]
	_player.teleport(IslandData.ground_point(lamp.x + 1.5, lamp.y) + Vector3.UP * 0.2, 0.0)
	await _frames(5)
	_expect(_lantern.near_refill(), "Junto a un farol la linterna esta en zona de recarga")
	_lantern.oil = 0.0
	_lantern._process(1.0)
	_expect(_lantern.oil >= Lantern.REFILL_RATE - 0.01 and _lantern.oil < Lantern.REFILL_RATE + 2.0, "Junto a un farol se recarga (%.1f)" % _lantern.oil)
	_lantern.oil = _lantern.max_oil
	_lantern.set_on(false)


func _test_map_rules() -> void:
	var md: MapData = _world.map_data
	var explorer: MapExplorer = _world.map_explorer
	# Primero la noche (y sus reglas), despues Lia va a un punto que nadie dibujo.
	_cycle.set_time(22.0)
	_world._update_night_rules()
	var p := IslandData.ground_point(160.0, -330.0) + Vector3.UP * 0.2
	_expect(not md.is_revealed(p.x, p.z), "El punto de prueba empieza sin dibujar")
	_player.teleport(p, 0.0)
	await _frames(3)
	explorer.explore_now()
	_expect(not md.is_revealed(p.x, p.z), "De noche con la linterna apagada no se dibuja el mapa")
	_lantern.set_on(true)
	await _frames(3)
	explorer.explore_now()
	_expect(md.is_revealed(p.x, p.z), "De noche con la linterna encendida se dibuja alrededor de Lia")
	_expect(not md.is_revealed(p.x + 30.0, p.z), "De noche el radio de dibujo es menor (30 m sigue en blanco)")
	_lantern.set_on(false)
	_cycle.set_time(12.0)
	await _frames(3)
	explorer.explore_now()
	_expect(md.is_revealed(p.x + 30.0, p.z), "De dia el radio de dibujo vuelve a ser amplio")


func _test_mist_and_shadows() -> void:
	var mist: Mist = _world.mist
	var spawner: ShadowSpawner = _world.shadow_spawner
	var hud: StatusHud = _world.status_hud
	var md: MapData = _world.map_data
	var village: Vector2 = IslandData.LANDMARKS.plaza
	var lamp: Vector2 = IslandData.LAMPS[0]
	var far := IslandData.ground_point(-100.0, -260.0) + Vector3.UP * 0.2
	_cycle.set_time(12.0)
	_expect(not mist.is_in_mist(far), "De dia no hay bruma")
	_cycle.set_time(23.0)
	_expect(mist.is_in_mist(far), "De noche hay bruma donde el mapa esta en blanco")
	_expect(not mist.is_in_mist(IslandData.ground_point(village.x, village.y)), "Lo que ya esta en el mapa no tiene bruma")
	_expect(not mist.is_in_mist(IslandData.ground_point(lamp.x + 6.0, lamp.y)), "Junto a un farol no hay bruma")
	var mat := mist.shader_material()
	await _frames(2)
	_expect(float(mat.get_shader_parameter("night")) > 0.99, "El shader de la bruma recibe la noche")
	# Lia entra a la bruma con la linterna apagada.
	_player.teleport(far, 0.0)
	await _frames(5)
	_expect(spawner.player_in_mist(), "Lia esta dentro de la bruma")
	_expect(hud.mist_warning_visible(), "El indicador avisa que Lia esta en la bruma")
	_expect(hud.clock_text() == _cycle.clock_text(), "El indicador muestra la hora")
	spawner._process(5.0)
	await _frames(2)
	_expect(spawner.active_shadows().size() >= 1, "En la bruma aparecen Sombras")
	# Una Sombra que toca a Lia la empuja hacia lo ultimo mapeado.
	spawner.clear_all()
	await _frames(40)
	var safe := spawner.last_mapped_point
	var shadow := spawner.spawn_near_player()
	_expect(shadow != null, "Se puede crear una Sombra junto a Lia")
	if shadow:
		shadow.global_position = _player.global_position + Vector3(0.6, 0.9, 0.0)
		var before := _player.global_position
		var pushes := spawner.push_count
		await _frames(3)
		_expect(spawner.push_count == pushes + 1, "La Sombra empuja a Lia al tocarla")
		_expect(_player.is_being_pushed(), "Lia pierde el control un instante al ser empujada")
		var dir := Vector3(_player.velocity.x, 0.0, _player.velocity.z).normalized()
		var to_safe := Vector3(safe.x - before.x, 0.0, safe.z - before.z).normalized()
		_expect(dir.dot(to_safe) > 0.7, "El empujon va hacia lo ultimo que estaba en el mapa")
	await _frames(40)
	# La linterna disuelve las Sombras cercanas.
	spawner.clear_all()
	await _frames(40)
	var s2 := spawner.spawn_near_player()
	if s2:
		s2.global_position = _player.global_position + Vector3(6.0, 0.9, 0.0)
		_lantern.set_on(true)
		await _frames(3)
		_expect(s2.is_dissolving, "La luz de la linterna disuelve a la Sombra")
		_lantern.set_on(false)
	await _frames(40)
	# Si su lugar queda dibujado en el mapa, la Sombra se desvanece.
	var s3 := spawner.spawn_near_player()
	if s3:
		md.reveal(s3.global_position.x, s3.global_position.z, 6.0)
		await _frames(3)
		_expect(s3.is_dissolving, "Fuera de la bruma la Sombra se desvanece")
	await _frames(40)
	var s4 := spawner.spawn_near_player()
	_cycle.set_time(DayNight.DAY_START - 0.01)
	_cycle.set_time(DayNight.DAY_START + 0.5)
	await _frames(3)
	_expect(s4 == null or s4.is_dissolving or not is_instance_valid(s4), "Al amanecer las Sombras se retiran")
	_expect(not spawner.player_in_mist(), "De dia Lia ya no esta en la bruma")


func _finish() -> void:
	if _failures.is_empty():
		print("OK test_night: reloj, faroles, linterna, reglas del mapa, bruma y Sombras")
		quit(0)
	else:
		for f in _failures:
			printerr("FAIL: " + f)
		quit(1)
