extends Node
## Opciones del jugador: idioma, volumen, camara, calidad grafica y pantalla.
## Se guardan en user://settings.cfg y se aplican al cambiar.

signal changed

const PATH_DEFAULT := "user://settings.cfg"
const LANGUAGES := ["es", "en"]
## Calidad grafica: 0 baja, 1 media, 2 alta.
const QUALITY_NAMES := ["Baja", "Media", "Alta"]

var path: String = PATH_DEFAULT
var language: String = "es"
## Volumen general, de la musica y de los efectos (ambiente e interfaz), de 0 a 1.
var volume: float = 0.8
var music_volume: float = 0.7
var effects_volume: float = 0.9
## Multiplicador de la sensibilidad de la camara.
var sensitivity: float = 1.0
var invert_x: bool = false
var invert_y: bool = false
var quality: int = 2
var fullscreen: bool = false


func _ready() -> void:
	load_settings()
	apply()


func load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(path) != OK:
		return
	language = str(cfg.get_value("general", "language", language))
	if not language in LANGUAGES:
		language = "es"
	volume = clampf(float(cfg.get_value("audio", "volume", volume)), 0.0, 1.0)
	music_volume = clampf(float(cfg.get_value("audio", "music", music_volume)), 0.0, 1.0)
	effects_volume = clampf(float(cfg.get_value("audio", "effects", effects_volume)), 0.0, 1.0)
	sensitivity = clampf(float(cfg.get_value("camera", "sensitivity", sensitivity)), 0.25, 3.0)
	invert_x = bool(cfg.get_value("camera", "invert_x", invert_x))
	invert_y = bool(cfg.get_value("camera", "invert_y", invert_y))
	quality = clampi(int(cfg.get_value("video", "quality", quality)), 0, 2)
	fullscreen = bool(cfg.get_value("video", "fullscreen", fullscreen))


func save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("general", "language", language)
	cfg.set_value("audio", "volume", volume)
	cfg.set_value("audio", "music", music_volume)
	cfg.set_value("audio", "effects", effects_volume)
	cfg.set_value("camera", "sensitivity", sensitivity)
	cfg.set_value("camera", "invert_x", invert_x)
	cfg.set_value("camera", "invert_y", invert_y)
	cfg.set_value("video", "quality", quality)
	cfg.set_value("video", "fullscreen", fullscreen)
	cfg.save(path)


## Aplica todo lo que no depende de la escena (idioma, volumen, ventana).
func apply() -> void:
	Localization.load_translations()
	TranslationServer.set_locale(language)
	SoundBuses.ensure()
	_set_bus("Master", volume)
	_set_bus("Music", music_volume)
	for bus_name in ["Effects", "Ambience", "UI"]:
		_set_bus(bus_name, effects_volume)
	if DisplayServer.get_name() != "headless":
		var mode := DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED
		if DisplayServer.window_get_mode() != mode:
			DisplayServer.window_set_mode(mode)
	changed.emit()


func _set_bus(bus_name: String, value: float) -> void:
	var bus := AudioServer.get_bus_index(bus_name)
	if bus == -1:
		return
	AudioServer.set_bus_volume_db(bus, linear_to_db(maxf(value, 0.0001)))
	AudioServer.set_bus_mute(bus, value <= 0.001)


## Cambia una opcion, la aplica y la guarda.
func set_value(key: String, value: Variant) -> void:
	set(key, value)
	apply()
	save_settings()


## Vuelve a los valores de fabrica.
func reset_defaults() -> void:
	language = "es"
	volume = 0.8
	music_volume = 0.7
	effects_volume = 0.9
	sensitivity = 1.0
	invert_x = false
	invert_y = false
	quality = 2
	fullscreen = false
	apply()
	save_settings()
