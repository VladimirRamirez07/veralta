extends Node
## Todo el audio del juego: efectos (con variantes y posicion en el mundo),
## sonidos de la interfaz, musica con fundido cruzado, remates cortos que
## bajan la musica mientras suenan, y capas de ambiente que suben y bajan
## suave.
##
## Los archivos estan en assets/audio y se generan con tools/audio (musica
## compuesta para el juego y efectos sintetizados, sin grabaciones externas).
## Buses: Music, Effects, Ambience y UI, todos hacia Master.

const MUSIC_DIR := "res://assets/audio/music/"
const SFX_DIR := "res://assets/audio/sfx/"
const AMBIENCE_DIR := "res://assets/audio/ambience/"
## Temas que se repiten en loop.
const MUSIC: Array[String] = ["menu", "day", "night", "interior"]
const STINGERS: Array[String] = ["sting_discovery", "sting_quest", "sting_lookout", "sting_sleep"]
## Efectos con varias versiones: se elige una al azar cada vez.
const VARIANTS := {"step_grass": 4, "step_stone": 4, "step_wood": 4, "step_sand": 4, "swim": 3, "climb": 3, "blip": 5}
const SFX: Array[String] = [
	"jump", "land_soft", "land_hard", "splash", "pickup", "page", "lantern_refill",
	"lantern_out", "door_open", "door_close", "whistle", "shadow_hiss", "shadow_vanish",
	"ui_click", "ui_hover", "ui_open", "ui_close", "ui_confirm",
]
const AMBIENCE: Array[String] = ["wind", "ocean", "birds", "crickets", "fountain", "waterfall", "fire", "windmill"]
## Volumen de base de la musica (dB) y cuanto baja con un remate.
const MUSIC_DB: float = -3.0
const DUCK_DB: float = -10.0
## Rapidez con que las capas de ambiente siguen su nivel (por segundo).
const AMBIENCE_SPEED: float = 0.6

## Lo ultimo que sono (para depurar) y cuantas veces sono cada cosa (para las pruebas).
var history: Array[String] = []
var counts: Dictionary = {}
## Sin pantalla (pruebas, CI) no se reproduce nada: el motor no mezcla audio
## ahi y lo que quedara sonando al cerrar se reportaria como perdido. Igual se
## registra todo lo que sonaria.
var silent: bool = false
var current_music: String = ""

var _streams: Dictionary = {}
var _music_players: Array[AudioStreamPlayer] = []
var _music_index: int = 0
var _music_tweens: Array = [null, null]
var _stinger_player: AudioStreamPlayer
var _duck: float = 0.0
var _duck_tween: Tween
var _amb_players: Dictionary = {}
var _amb_levels: Dictionary = {}
var _amb_targets: Dictionary = {}
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	silent = DisplayServer.get_name() == "headless"
	SoundBuses.ensure()
	_rng.randomize()
	for i in 2:
		var p := AudioStreamPlayer.new()
		p.name = "Music%d" % i
		p.bus = "Music"
		p.volume_db = -80.0
		add_child(p)
		_music_players.append(p)
	_stinger_player = AudioStreamPlayer.new()
	_stinger_player.name = "Stinger"
	_stinger_player.bus = "Music"
	add_child(_stinger_player)
	_stinger_player.finished.connect(_unduck)


## Cierra el juego dejando que el audio se apague antes (asi no queda nada sonando al salir).
func quit_game() -> void:
	set_process(false)
	current_music = ""
	for player in get_tree().root.find_children("*", "AudioStreamPlayer", true, false):
		(player as AudioStreamPlayer).stop()
	for player in get_tree().root.find_children("*", "AudioStreamPlayer3D", true, false):
		(player as AudioStreamPlayer3D).stop()
	await get_tree().create_timer(0.15).timeout
	get_tree().quit()


func _exit_tree() -> void:
	# Al cerrar: parar todo y soltar los archivos cargados.
	for child in get_children():
		if child is AudioStreamPlayer:
			(child as AudioStreamPlayer).stop()
			(child as AudioStreamPlayer).stream = null
	_streams.clear()
	_amb_players.clear()
	for tw in _music_tweens:
		if tw:
			(tw as Tween).kill()


## Carga (una sola vez) un archivo de audio.
func stream(path: String) -> AudioStream:
	if not _streams.has(path):
		var s: AudioStream = load(path)
		_streams[path] = s
	return _streams[path]


func sfx_path(name: String) -> String:
	var file := name
	if VARIANTS.has(name):
		file = "%s_%d" % [name, _rng.randi_range(0, int(VARIANTS[name]) - 1)]
	return SFX_DIR + file + ".ogg"


## Reproduce un efecto. at = posicion en el mundo (Vector3) o null para
## escucharlo sin direccion. pitch_jitter varia un poco la altura.
func play_sfx(name: String, at: Variant = null, volume_db: float = 0.0, pitch_jitter: float = 0.06, bus: String = "Effects") -> Node:
	var s := stream(sfx_path(name))
	if s == null:
		return null
	_remember(name)
	if silent:
		return null
	var pitch := 1.0 + _rng.randf_range(-pitch_jitter, pitch_jitter)
	var scene := get_tree().current_scene
	if at is Vector3 and scene is Node3D:
		var p3 := AudioStreamPlayer3D.new()
		p3.stream = s
		p3.bus = bus
		p3.volume_db = volume_db
		p3.pitch_scale = pitch
		p3.unit_size = 6.0
		p3.max_distance = 60.0
		p3.attenuation_filter_cutoff_hz = 9000.0
		scene.add_child(p3)
		p3.global_position = at
		p3.finished.connect(p3.queue_free)
		p3.play()
		return p3
	var p := AudioStreamPlayer.new()
	p.stream = s
	p.bus = bus
	p.volume_db = volume_db
	p.pitch_scale = pitch
	add_child(p)
	p.finished.connect(p.queue_free)
	p.play()
	return p


## Sonido de la interfaz (sin variar la altura).
func play_ui(name: String, volume_db: float = 0.0) -> void:
	play_sfx(name, null, volume_db, 0.0, "UI")


# --- musica -------------------------------------------------------------------------

## Cambia de tema con un fundido cruzado. "" = silencio.
func play_music(track: String, fade_time: float = 2.5) -> void:
	if track == current_music:
		return
	current_music = track
	_remember("music:" + track)
	_fade_player(_music_index, -80.0, fade_time, true)
	if track == "":
		return
	_music_index = 1 - _music_index
	var p := _music_players[_music_index]
	var s := stream(MUSIC_DIR + track + ".ogg")
	if s is AudioStreamOggVorbis:
		(s as AudioStreamOggVorbis).loop = true
	p.stream = s
	p.volume_db = -60.0
	if not silent:
		p.play()
	_fade_player(_music_index, _music_db(), fade_time, false)


func stop_music(fade_time: float = 2.0) -> void:
	play_music("", fade_time)


## Remate corto (descubrir, mision, mirador, dormir): baja la musica mientras suena.
func stinger(name: String) -> void:
	var s := stream(MUSIC_DIR + name + ".ogg")
	if s == null:
		return
	_remember(name)
	_stinger_player.stream = s
	_stinger_player.volume_db = -1.0
	_set_duck(1.0, 0.4)
	if silent:
		get_tree().create_timer(s.get_length()).timeout.connect(_unduck)
	else:
		_stinger_player.play()


func is_ducked() -> bool:
	return _duck > 0.5


func _unduck() -> void:
	_set_duck(0.0, 1.5)


func _set_duck(target: float, time: float) -> void:
	if _duck_tween:
		_duck_tween.kill()
	_duck_tween = create_tween()
	_duck_tween.tween_method(_apply_duck, _duck, target, time)


func _apply_duck(value: float) -> void:
	_duck = value
	var p := _music_players[_music_index]
	if p.playing and (_music_tweens[_music_index] == null or not (_music_tweens[_music_index] as Tween).is_running()):
		p.volume_db = _music_db()


func _music_db() -> float:
	return MUSIC_DB + DUCK_DB * _duck


func _fade_player(index: int, target_db: float, time: float, stop_after: bool) -> void:
	if _music_tweens[index]:
		(_music_tweens[index] as Tween).kill()
	var p := _music_players[index]
	if not p.playing:
		return
	var tw := create_tween()
	tw.tween_property(p, "volume_db", target_db, maxf(time, 0.01))
	if stop_after:
		tw.tween_callback(p.stop)
	_music_tweens[index] = tw


# --- ambiente ---------------------------------------------------------------------------

## Nivel de una capa de ambiente (0 a 1). La capa sube o baja suave hacia ese valor.
func set_ambience(name: String, level: float) -> void:
	_amb_targets[name] = clampf(level, 0.0, 1.0)
	if not _amb_players.has(name):
		var p := AudioStreamPlayer.new()
		p.name = "Amb_" + name
		p.bus = "Ambience"
		var s := stream(AMBIENCE_DIR + name + ".ogg")
		if s is AudioStreamOggVorbis:
			(s as AudioStreamOggVorbis).loop = true
		p.stream = s
		p.volume_db = -80.0
		add_child(p)
		_amb_players[name] = p
		_amb_levels[name] = 0.0


func ambience_level(name: String) -> float:
	return float(_amb_levels.get(name, 0.0))


## Apaga todas las capas (al volver al menu).
func clear_ambience() -> void:
	for name in _amb_targets:
		_amb_targets[name] = 0.0


## Un loop con posicion (fuente, cascada, fuego, molino) que vive en la escena.
func loop_3d(name: String, parent: Node3D, at: Vector3, volume_db: float = 0.0, unit_size: float = 8.0, max_distance: float = 70.0) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.name = "Loop_" + name
	var s := stream(AMBIENCE_DIR + name + ".ogg")
	if s is AudioStreamOggVorbis:
		s = (s as AudioStreamOggVorbis).duplicate()
		(s as AudioStreamOggVorbis).loop = true
	p.stream = s
	p.bus = "Ambience"
	p.volume_db = volume_db
	p.unit_size = unit_size
	p.max_distance = max_distance
	p.autoplay = not silent
	parent.add_child(p)
	p.global_position = at
	if not silent and not p.playing and p.is_inside_tree():
		p.play()
	return p


func _process(delta: float) -> void:
	for name in _amb_targets:
		var level: float = move_toward(_amb_levels[name], _amb_targets[name], AMBIENCE_SPEED * delta)
		_amb_levels[name] = level
		var p: AudioStreamPlayer = _amb_players[name]
		if level <= 0.001:
			if p.playing:
				p.stop()
			continue
		if not p.playing and not silent:
			p.play(_rng.randf() * maxf(p.stream.get_length() - 1.0, 0.0))
		p.volume_db = linear_to_db(level)


func _remember(name: String) -> void:
	history.append(name)
	if history.size() > 80:
		history.remove_at(0)
	counts[name] = int(counts.get(name, 0)) + 1


## Cuantas veces sono algo desde que arranco el juego.
func count(name: String) -> int:
	return int(counts.get(name, 0))
