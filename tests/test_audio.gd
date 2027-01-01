extends SceneTree

## Pruebas del audio (en CI).
## Uso: godot --headless --path . --script res://tests/test_audio.gd
##
## 1. Todos los archivos de musica, efectos y ambiente existen y cargan.
## 2. Los buses existen y los volumenes de musica y efectos se aplican y guardan.
## 3. La musica sigue al mundo: dia, noche e interior, con remates que la bajan.
## 4. El ambiente cambia con el lugar y la hora: mar en la costa, pajaros de
##    dia, grillos de noche, silencio afuera cuando Lia esta adentro.
## 5. Los pasos suenan distinto en pasto, arena, piedra y madera.
## 6. Saltar, caer al agua, juntar cosas, abrir puertas, dialogos y menus suenan.
## 7. La fuente, las cascadas, los molinos y el fuego de la posada suenan donde estan.

const ISLAND: String = "res://scenes/world/island.tscn"

var _world: Node3D
var _failures: Array[String] = []
var _snd: Node


func _initialize() -> void:
	_world = load(ISLAND).instantiate()
	_world.cinematics_enabled = false
	_world.autosave_enabled = false
	root.add_child(_world)
	current_scene = _world
	_run()


func _run() -> void:
	await _frames(10)
	_snd = root.get_node("Sound")
	_world.day_night.frozen = true
	_world.day_night.set_time(10.0)
	_test_files()
	_test_buses()
	await _test_music()
	await _test_ambience()
	await _test_footsteps()
	await _test_events()
	_test_loops()
	_finish()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _seconds(t: float) -> void:
	var steps := int(t * Engine.physics_ticks_per_second)
	for i in steps:
		await physics_frame


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)


# --- 1. archivos ------------------------------------------------------------------------

func _test_files() -> void:
	for track in Sound.MUSIC:
		var s := load(Sound.MUSIC_DIR + track + ".ogg") as AudioStreamOggVorbis
		_expect(s != null and s.get_length() > 45.0, "El tema %s existe y dura mas de 45 s" % track)
	for name in Sound.STINGERS:
		var s := load(Sound.MUSIC_DIR + name + ".ogg") as AudioStreamOggVorbis
		_expect(s != null and s.get_length() > 2.0 and s.get_length() < 15.0, "El remate %s existe y es corto" % name)
	for name in Sound.SFX:
		var s := load(Sound.SFX_DIR + name + ".ogg") as AudioStreamOggVorbis
		_expect(s != null and s.get_length() > 0.03, "El efecto %s existe" % name)
	for name in Sound.VARIANTS:
		for i in int(Sound.VARIANTS[name]):
			_expect(load(Sound.SFX_DIR + "%s_%d.ogg" % [name, i]) is AudioStreamOggVorbis, "La variante %s_%d existe" % [name, i])
	for name in Sound.AMBIENCE:
		var s := load(Sound.AMBIENCE_DIR + name + ".ogg") as AudioStreamOggVorbis
		_expect(s != null and s.get_length() > 8.0, "El ambiente %s existe" % name)


# --- 2. buses y volumen --------------------------------------------------------------

func _test_buses() -> void:
	for bus in SoundBuses.NAMES:
		var idx := AudioServer.get_bus_index(bus)
		_expect(idx != -1 and AudioServer.get_bus_send(idx) == "Master", "Existe el bus %s" % bus)
	var settings: Node = root.get_node("Settings")
	var saved_path: String = settings.path
	var old_music: float = settings.music_volume
	var old_fx: float = settings.effects_volume
	settings.path = "user://test_audio_settings.cfg"
	settings.set_value("music_volume", 0.5)
	settings.set_value("effects_volume", 0.25)
	_expect(is_equal_approx(AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Music")), linear_to_db(0.5)), "El volumen de la musica se aplica al bus")
	_expect(is_equal_approx(AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Effects")), linear_to_db(0.25)), "El volumen de los efectos se aplica al bus")
	_expect(is_equal_approx(AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Ambience")), linear_to_db(0.25)), "El ambiente sigue al volumen de efectos")
	settings.music_volume = 1.0
	settings.load_settings()
	_expect(is_equal_approx(settings.music_volume, 0.5), "El volumen de la musica se guarda")
	settings.set_value("music_volume", 0.0)
	_expect(AudioServer.is_bus_mute(AudioServer.get_bus_index("Music")), "La musica en 0 queda muda")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(settings.path))
	settings.path = saved_path
	settings.music_volume = old_music
	settings.effects_volume = old_fx
	settings.apply()


# --- 3. musica --------------------------------------------------------------------------

func _test_music() -> void:
	await _seconds(0.5)
	_expect(_snd.current_music == "day", "De dia suena el tema de la isla (%s)" % _snd.current_music)
	_world.day_night.set_time(21.0)
	await _seconds(0.5)
	_expect(_snd.current_music == "night", "De noche cambia al tema nocturno (%s)" % _snd.current_music)
	var interiors: Interiors = _world.interiors
	var doors: int = _snd.count("door_open")
	await interiors.enter("posada")
	await create_timer(0.8).timeout
	await _seconds(0.5)
	_expect(_snd.count("door_open") > doors, "Al entrar suena la puerta")
	_expect(_snd.current_music == "interior", "Adentro suena el tema de las casas (%s)" % _snd.current_music)
	for name in ["wind", "ocean", "birds", "crickets"]:
		_expect(_snd._amb_targets.get(name, 0.0) == 0.0, "Adentro no se oye %s" % name)
	await interiors.exit()
	await create_timer(0.8).timeout
	await _seconds(0.5)
	_expect(_snd.current_music == "night", "Al salir vuelve la musica de afuera")
	_world.day_night.set_time(10.0)
	await _seconds(0.5)
	# Remate: baja la musica mientras suena.
	var quests: int = _snd.count("sting_quest")
	_snd.stinger("sting_quest")
	await create_timer(0.6).timeout
	_expect(_snd.count("sting_quest") == quests + 1 and _snd.is_ducked(), "Un remate baja la musica")
	var music_player: AudioStreamPlayer = _snd._music_players[_snd._music_index]
	_expect(music_player.stream is AudioStreamOggVorbis and (music_player.stream as AudioStreamOggVorbis).loop and music_player.stream.resource_path.ends_with("day.ogg"), "La musica del dia esta cargada en loop")
	_expect(_snd.silent, "Sin pantalla el audio no se reproduce (solo se registra)")


# --- 4. ambiente --------------------------------------------------------------------

func _level_after(pos: Vector3, hour: float) -> void:
	_world.day_night.set_time(hour)
	_world.player.teleport(pos, 0.0)
	await _seconds(0.5)


func _test_ambience() -> void:
	var beach := IslandData.ground_point(28.0, 452.0) + Vector3.UP * 0.2
	await _level_after(beach, 11.0)
	var coast: float = _snd._amb_targets.get("ocean", 0.0)
	_expect(coast > 0.6, "En la playa se oye el mar (%.2f)" % coast)
	var heart: Vector2 = IslandData.LANDMARKS.heart
	var inland := IslandData.ground_point(heart.x - 60.0, heart.y + 40.0) + Vector3.UP * 0.2
	await _level_after(inland, 11.0)
	var far_sea: float = _snd._amb_targets.get("ocean", 0.0)
	_expect(far_sea < coast * 0.5, "Tierra adentro el mar se oye poco (%.2f)" % far_sea)
	_expect(_snd._amb_targets.get("wind", 0.0) > 0.4, "En lo alto sopla el viento")
	var plaza: Vector3 = _world.villagers.anchors.plaza
	await _level_after(plaza + Vector3.UP * 0.2, 11.0)
	_expect(_snd._amb_targets.get("birds", 0.0) > _snd._amb_targets.get("crickets", 0.0), "De dia cantan los pajaros")
	await _level_after(plaza + Vector3.UP * 0.2, 23.0)
	_expect(_snd._amb_targets.get("crickets", 0.0) > 0.5 and _snd._amb_targets.get("birds", 0.0) < 0.1, "De noche se oyen los grillos")
	await _seconds(2.0)
	_expect(_snd.ambience_level("crickets") > 0.3, "Las capas suben de a poco hasta su nivel")
	_world.day_night.set_time(10.0)


# --- 5. pasos ---------------------------------------------------------------------------

func _walk(from: Vector3, yaw: float, seconds: float) -> void:
	var player: Player = _world.player
	player.teleport(from, yaw)
	await _seconds(0.3)
	Input.action_press("move_forward")
	await _seconds(seconds)
	Input.action_release("move_forward")
	await _seconds(0.2)


func _test_footsteps() -> void:
	var audio: WorldAudio = _world.world_audio
	var props: IslandProps = _world.props
	var plaza: Node3D = props.landmark_nodes.plaza
	var cases := [
		["stone", plaza.global_position + Vector3(4.0, props.plaza_floor_height + 0.3, -3.0)],
		["wood", Vector3(0.0, 2.6, 470.0)],
		["sand", IslandData.ground_point(28.0, 449.0) + Vector3.UP * 0.3],
		["grass", IslandData.ground_point(-60.0, 360.0) + Vector3.UP * 0.3],
	]
	for c in cases:
		var surface: String = c[0]
		var p: Vector3 = c[1]
		var yaw := 0.0
		if surface == "wood":
			yaw = PI
		var before: int = _snd.count("step_" + surface)
		var steps_before := audio.steps
		await _walk(p, yaw, 1.6)
		_expect(audio.steps > steps_before + 1, "Caminar hace sonar pasos en %s (%d)" % [surface, audio.steps - steps_before])
		_expect(_snd.count("step_" + surface) > before, "Los pasos suenan a %s (ultimo: %s)" % [surface, audio.last_surface])
	# Adentro se pisa madera.
	await _world.interiors.enter("taller")
	await create_timer(0.8).timeout
	_expect(audio.surface_under(_world.player) == "wood", "El piso de las casas suena a madera")
	await _world.interiors.exit()
	await create_timer(0.8).timeout


# --- 6. eventos --------------------------------------------------------------------------

func _test_events() -> void:
	var player: Player = _world.player
	var plaza: Vector3 = _world.villagers.anchors.plaza
	player.teleport(IslandData.ground_point(-60.0, 360.0) + Vector3.UP * 0.2, 0.0)
	await _seconds(0.5)
	var jumps: int = _snd.count("jump")
	Input.action_press("jump")
	await _seconds(0.1)
	Input.action_release("jump")
	await _seconds(1.2)
	_expect(_snd.count("jump") > jumps, "Saltar suena")
	# Caer al mar.
	var splashes: int = _snd.count("splash")
	var sea := Vector3(40.0, 6.0, 520.0)
	player.teleport(sea, 0.0)
	await _seconds(2.0)
	_expect(player.is_swimming() and _snd.count("splash") > splashes, "Caer al agua salpica")
	player.teleport(plaza + Vector3.UP * 0.3, 0.0)
	await _seconds(0.4)
	var picks: int = _snd.count("pickup")
	_world.inventory.add("mushroom")
	_expect(_snd.count("pickup") > picks, "Juntar algo suena")
	var blips: int = _snd.count("blip")
	_world._on_talk_requested(_world.villagers.npcs.marisol)
	await _frames(5)
	_expect(_snd.count("blip") > blips, "Cada linea de dialogo tiene su sonido")
	_world.dialogue_box.force_end()
	await _frames(5)
	var opens: int = _snd.count("ui_open")
	_world.map_screen.open()
	await _frames(3)
	_expect(_snd.count("ui_open") > opens, "Abrir el mapa suena")
	var closes: int = _snd.count("ui_close")
	_world.map_screen.close()
	await _frames(3)
	_expect(_snd.count("ui_close") > closes, "Cerrar el mapa suena")
	var discoveries: int = _snd.count("sting_discovery")
	_world._on_zone_discovered(IslandData.zone_by_id("llanos"), true)
	_expect(_snd.count("sting_discovery") > discoveries, "Descubrir una zona tiene su remate")
	var hovers: int = _snd.count("ui_hover")
	var button := InkButton.new("Prueba")
	_world.add_child(button)
	button.grab_focus()
	await _frames(2)
	_expect(_snd.count("ui_hover") > hovers, "Los botones suenan al elegirlos")
	button.queue_free()


# --- 7. loops con posicion ---------------------------------------------------------

func _test_loops() -> void:
	var props: IslandProps = _world.props
	_expect(props.fountain.get_node_or_null("Loop_fountain") is AudioStreamPlayer3D, "La fuente suena")
	var falls: Waterfalls = _world.waterfalls
	var n := 0
	for child in falls.get_children():
		if child is AudioStreamPlayer3D:
			n += 1
	_expect(n == falls.bases.size() and n > 0, "Cada cascada suena (%d)" % n)
	for id in ["windmill_1", "windmill_2", "windmill_3"]:
		_expect((props.landmark_nodes[id] as Node3D).get_node_or_null("Loop_windmill") is AudioStreamPlayer3D, "El molino %s cruje" % id)
	var fire := _world.interiors.get_node_or_null("PosadaRoom/Fire/Loop_fire") as AudioStreamPlayer3D
	_expect(fire != null and fire.stream is AudioStreamOggVorbis and (fire.stream as AudioStreamOggVorbis).loop, "El fuego de la posada crepita")


func _finish() -> void:
	if _failures.is_empty():
		print("OK test_audio: archivos, buses, volumenes, musica, ambiente, pasos, eventos y loops")
		quit(0)
	else:
		for f in _failures:
			printerr("FAIL: " + f)
		quit(1)
