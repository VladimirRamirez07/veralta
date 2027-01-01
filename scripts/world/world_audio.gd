class_name WorldAudio
extends Node
## El sonido de la isla: elige la musica (dia, noche o interior), sube y baja
## las capas de ambiente segun donde esta Lia (viento en lo alto, mar cerca de
## la costa, pajaros de dia, grillos de noche), pone loops con posicion
## (fuente, cascadas, molinos, fuego de la posada) y hace sonar los pasos, los
## saltos, el agua, la escalada y los objetos.

## Largo del paso segun la velocidad: caminando ~0.7 m, corriendo ~1.6 m.
const STRIDE_MIN: float = 0.7
const STRIDE_MAX: float = 1.7
const SAND_HEIGHT: float = 3.2

var world: Node3D
var player: Player
var day_night: DayNight
## Donde piso Lia la ultima vez (grass, sand, stone, wood), para las pruebas.
var last_surface: String = ""
var steps: int = 0

var _stride_left: float = 0.0
var _last_pos: Vector3
var _timer: float = 0.0
var _stroke_timer: float = 0.0
var _glide: AudioStreamPlayer
var _was_refilling: bool = false
var _coast_level: float = 0.0


func setup(island: Node3D) -> void:
	world = island
	player = island.player
	day_night = island.day_night
	_last_pos = player.global_position
	var snd: Node = Game.sound()
	snd.clear_ambience()
	# Loops con posicion.
	var props: IslandProps = island.props
	if props.fountain:
		snd.loop_3d("fountain", props.fountain, props.fountain.global_position + Vector3.UP * 1.2, -2.0, 5.0, 40.0)
	var falls: Waterfalls = island.waterfalls
	for p in falls.bases:
		snd.loop_3d("waterfall", falls, p + Vector3.UP * 4.0, 2.0, 14.0, 140.0)
	for id in ["windmill_1", "windmill_2", "windmill_3"]:
		var wm: Node3D = props.landmark_nodes[id]
		snd.loop_3d("windmill", wm, wm.global_position + Vector3(0, 8.4, -2.0), -4.0, 6.0, 45.0)
	var fire := island.interiors.get_node_or_null("PosadaRoom/Fire") as Node3D
	if fire:
		snd.loop_3d("fire", fire, fire.global_position, 0.0, 3.0, 14.0)
	# Viento del planeador (sigue a Lia, suena fuerte solo al planear).
	_glide = AudioStreamPlayer.new()
	_glide.name = "GlideWind"
	_glide.bus = "Effects"
	var wind: AudioStream = snd.stream(Sound.AMBIENCE_DIR + "wind.ogg")
	if wind is AudioStreamOggVorbis:
		wind = (wind as AudioStreamOggVorbis).duplicate()
		(wind as AudioStreamOggVorbis).loop = true
	_glide.stream = wind
	_glide.pitch_scale = 1.35
	_glide.volume_db = -80.0
	add_child(_glide)
	# Eventos.
	player.jumped.connect(func() -> void: snd.play_sfx("jump", player.global_position, -4.0))
	player.landed.connect(_on_landed)
	player.mode_changed.connect(_on_mode_changed)
	player.lantern.ran_out.connect(func() -> void: snd.play_sfx("lantern_out", player.global_position))
	island.inventory.item_added.connect(func(_id: String, _c: int, _t: int) -> void: snd.play_sfx("pickup", null, -3.0, 0.0))
	island.collectibles.collected.connect(func(_p: Pickup) -> void: snd.play_sfx("page", null, -2.0, 0.0))
	island.quests.quest_completed.connect(func(_id: String) -> void: snd.stinger("sting_quest"))
	island.lookouts.lit.connect(func(_id: String) -> void: snd.stinger("sting_lookout"))
	island.interiors.entered.connect(func(_id: String) -> void: snd.play_sfx("door_close", null, -4.0))
	island.interiors.exited.connect(func(_id: String) -> void: snd.play_sfx("door_close", null, -4.0))
	island.interiors.sleep_requested.connect(_on_sleep)
	island.dialogue_box.line_shown.connect(func(_speaker: String) -> void: snd.play_sfx("blip", null, -8.0, 0.02, "UI"))
	island.shadow_spawner.shadow_spawned.connect(_on_shadow)
	for screen in [island.map_screen, island.journal, island.pause_menu]:
		screen.opened.connect(func() -> void: snd.play_ui("ui_open", -3.0))
		screen.closed.connect(func() -> void: snd.play_ui("ui_close", -3.0))
	_update_mix(true)


func _on_landed(fall_speed: float) -> void:
	if player.is_swimming():
		return
	var hard := fall_speed >= 13.0
	if fall_speed >= 4.0:
		Game.sound().play_sfx("land_hard" if hard else "land_soft", player.global_position, 0.0 if hard else -3.0)
	_stride_left = 0.3


func _on_mode_changed(mode: int) -> void:
	if mode == Player.Mode.SWIM:
		Game.sound().play_sfx("splash", player.global_position, -1.0)
		_stroke_timer = 0.6


func _on_sleep() -> void:
	var hour := day_night.time_of_day
	if hour >= 17.5 or hour < 6.0:
		Game.sound().stinger("sting_sleep")


func _on_shadow(shadow: MistShadow) -> void:
	Game.sound().play_sfx("shadow_hiss", shadow.global_position, -2.0)
	shadow.dissolved.connect(func() -> void:
		if is_instance_valid(shadow):
			Game.sound().play_sfx("shadow_vanish", shadow.global_position, -2.0))


## Un zona nueva descubierta por primera vez.
func discovered() -> void:
	Game.sound().stinger("sting_discovery")


func _physics_process(delta: float) -> void:
	if player == null:
		return
	var pos := player.global_position
	var moved := Vector2(pos.x - _last_pos.x, pos.z - _last_pos.z).length()
	_last_pos = pos
	if moved > 3.0:
		# Teletransporte (entrar a un interior, cargar): no cuenta como pasos.
		moved = 0.0
	var speed := moved / maxf(delta, 0.0001)
	if player.mode == Player.Mode.GROUND and player.is_on_floor() and speed > 0.4:
		_stride_left -= moved
		if _stride_left <= 0.0:
			_stride_left = lerpf(STRIDE_MIN, STRIDE_MAX, clampf(speed / 8.25, 0.0, 1.0))
			_footstep(speed)
	elif player.is_swimming() and speed > 0.5:
		_stroke_timer -= delta
		if _stroke_timer <= 0.0:
			_stroke_timer = 0.75
			Game.sound().play_sfx("swim", pos, -5.0)
	elif player.is_climbing() and player.velocity.length() > 0.3:
		_stroke_timer -= delta
		if _stroke_timer <= 0.0:
			_stroke_timer = 0.5
			Game.sound().play_sfx("climb", pos, -6.0)


func _footstep(speed: float) -> void:
	var surface := surface_under(player)
	last_surface = surface
	steps += 1
	var loud := lerpf(-12.0, -4.0, clampf(speed / 8.25, 0.0, 1.0))
	Game.sound().play_sfx("step_" + surface, player.global_position, loud, 0.08)


## Que hay bajo los pies: madera (muelle, interiores), piedra (plaza, fuente,
## miradores, rocas), arena (la costa baja) o pasto.
func surface_under(who: Node3D) -> String:
	var space := who.get_world_3d().direct_space_state
	var from := who.global_position + Vector3.UP * 0.3
	var query := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 1.6)
	query.exclude = [who.get_rid()]
	var hit := space.intersect_ray(query)
	if hit.is_empty():
		return "grass"
	var node := hit.collider as Node
	var terrain: Node = world.terrain
	var dock: Node = world.props.landmark_nodes.get("dock")
	var n := node
	while n:
		if n == terrain:
			return "sand" if who.global_position.y < SAND_HEIGHT else "grass"
		if n == dock or n == world.interiors:
			return "wood"
		n = n.get_parent()
	return "stone"


func _process(delta: float) -> void:
	if player == null:
		return
	_timer -= delta
	if _timer <= 0.0:
		_timer = 0.3
		_update_mix(false)
	# Viento del planeador.
	var glide_target := -6.0 if player.is_gliding() else -80.0
	_glide.volume_db = move_toward(_glide.volume_db, glide_target, 90.0 * delta)
	if _glide.volume_db > -79.0 and not _glide.playing and not Game.sound().silent:
		_glide.play()
	elif _glide.volume_db <= -79.0 and _glide.playing:
		_glide.stop()
	# La linterna al recargarse en un farol.
	var refilling: bool = player.lantern.near_refill() and player.lantern.oil < player.lantern.max_oil - 0.5
	if refilling and not _was_refilling:
		Game.sound().play_sfx("lantern_refill", player.global_position, -3.0)
	_was_refilling = refilling


## Elige la musica y los niveles de ambiente.
func _update_mix(_instant: bool) -> void:
	var snd: Node = Game.sound()
	var inside: bool = player.in_interior
	var night := day_night.is_night()
	var track := "interior" if inside else ("night" if night else "day")
	snd.play_music(track, 3.0)
	if inside:
		for layer in ["wind", "ocean", "birds", "crickets"]:
			snd.set_ambience(layer, 0.0)
		return
	var pos := player.global_position
	var day := day_night.daylight()
	var height := clampf((pos.y - 10.0) / 110.0, 0.0, 1.0)
	snd.set_ambience("wind", 0.3 + height * 0.6 + (0.2 if player.is_gliding() else 0.0))
	_coast_level = _coast_factor(pos)
	snd.set_ambience("ocean", _coast_level * 0.9)
	var zone: Dictionary = IslandData.zone_at(pos.x, pos.z)
	var forest := 1.0 if zone.get("id", "") == "bosque" else 0.55
	snd.set_ambience("birds", day * forest * (1.0 - height * 0.7))
	snd.set_ambience("crickets", day_night.night_factor() * (1.0 - height))


## Cuanto se oye el mar: 1 en la playa, 0 tierra adentro.
func _coast_factor(pos: Vector3) -> float:
	var best := 999.0
	for k in 12:
		var a := TAU * k / 12.0
		for r in [15.0, 35.0, 70.0, 120.0]:
			var x: float = pos.x + cos(a) * r
			var z: float = pos.z + sin(a) * r
			if IslandData.height_at(x, z) < 0.0:
				best = minf(best, r)
				break
	return clampf(1.0 - (best - 15.0) / 110.0, 0.0, 1.0)
