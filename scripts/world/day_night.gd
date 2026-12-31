class_name DayNight
extends Node
## Ciclo de dia y noche. Un dia completo dura 20 minutos reales: de 06:00 a
## 19:00 pasan 13 minutos (una hora del juego por minuto) y la noche, de
## 19:00 a 06:00, pasa en 7 minutos. Mueve el sol y la luna, y cambia el cielo,
## la luz ambiente y la niebla de distancia. El cielo es un shader propio
## (shaders/sky.gdshader) con nubes, estrellas y luna; aqui se le pasan los
## colores y las direcciones del sol y la luna.

signal hour_changed(hour: int)
signal night_started
signal day_started

const DAY_START: float = 6.0
const NIGHT_START: float = 19.0
const DAY_REAL_MINUTES: float = 13.0
const NIGHT_REAL_MINUTES: float = 7.0

@export var sun_path: NodePath
@export var moon_path: NodePath
@export var environment_path: NodePath
## Hora con la que empieza la partida.
@export var start_time: float = 9.0
## Multiplicador para pruebas (1 = velocidad normal).
@export var time_scale: float = 1.0
## Pausar el reloj (cinematicas, menus).
@export var frozen: bool = false

var time_of_day: float = 9.0

var _sun: DirectionalLight3D
var _moon: DirectionalLight3D
var _env: Environment
var _sky: ShaderMaterial
## Dias completos desde que empezo la partida (mueve la fase de la luna).
var days_passed: int = 0
var _was_night: bool = false
var _last_hour: int = -1

# Colores del cielo para el dia, el atardecer y la noche.
const SKY_TOP := [Color(0.2, 0.43, 0.8), Color(0.32, 0.4, 0.62), Color(0.025, 0.04, 0.1)]
const SKY_HORIZON := [Color(0.7, 0.82, 0.92), Color(0.98, 0.66, 0.4), Color(0.07, 0.1, 0.18)]
const SKY_GROUND := [Color(0.26, 0.36, 0.42), Color(0.34, 0.3, 0.3), Color(0.03, 0.04, 0.07)]
const FOG_COLOR := [Color(0.72, 0.8, 0.88), Color(0.86, 0.68, 0.54), Color(0.08, 0.11, 0.19)]
const SUN_COLOR := [Color(1.0, 0.95, 0.86), Color(1.0, 0.6, 0.34)]
## Altura maxima de la luna en grados.
const MOON_MAX_ELEVATION: float = 46.0


func _ready() -> void:
	_sun = get_node_or_null(sun_path)
	_moon = get_node_or_null(moon_path)
	var world_env: WorldEnvironment = get_node_or_null(environment_path)
	if world_env:
		_env = world_env.environment
		if _env.sky and _env.sky.sky_material is ShaderMaterial:
			_sky = _env.sky.sky_material
	set_time(start_time)


func _process(delta: float) -> void:
	if frozen:
		return
	advance_real_seconds(delta * time_scale)


## Avanza el reloj como si pasaran tantos segundos reales.
func advance_real_seconds(seconds: float) -> void:
	set_time(time_of_day + seconds * hours_per_real_second())


## Horas del juego por segundo real, segun sea de dia o de noche.
func hours_per_real_second() -> float:
	if is_daytime_hours(time_of_day):
		return (NIGHT_START - DAY_START) / (DAY_REAL_MINUTES * 60.0)
	return (24.0 - NIGHT_START + DAY_START) / (NIGHT_REAL_MINUTES * 60.0)


static func is_daytime_hours(t: float) -> bool:
	return t >= DAY_START and t < NIGHT_START


func is_night() -> bool:
	return not is_daytime_hours(time_of_day)


func set_time(hours: float) -> void:
	var previous := time_of_day
	time_of_day = fposmod(hours, 24.0)
	if hours >= 24.0 and previous > 12.0:
		days_passed += 1
	var hour := int(time_of_day)
	if hour != _last_hour:
		_last_hour = hour
		hour_changed.emit(hour)
	var night := is_night()
	if night != _was_night:
		_was_night = night
		if night:
			night_started.emit()
		else:
			day_started.emit()
	_apply_lighting()


## Altura del sol en grados: sube desde 06:00, baja hasta ponerse a las 19:00.
func sun_elevation_deg() -> float:
	var t := time_of_day
	if is_daytime_hours(t):
		return sin((t - DAY_START) / (NIGHT_START - DAY_START) * PI) * 62.0
	var night_len := 24.0 - NIGHT_START + DAY_START
	var into_night := fposmod(t - NIGHT_START, 24.0)
	return -sin(into_night / night_len * PI) * 40.0


## Que tanto es de dia, de 0 (noche cerrada) a 1 (pleno dia), con transicion
## suave alrededor del amanecer y el atardecer.
func daylight() -> float:
	return smoothstep(-8.0, 12.0, sun_elevation_deg())


## Fuerza de la noche para la bruma: 0 de dia, 1 de noche cerrada.
func night_factor() -> float:
	return 1.0 - smoothstep(-6.0, 4.0, sun_elevation_deg())


## Hora como texto, por ejemplo "07:05".
func clock_text() -> String:
	# Minutos totales con un margen minimo para que 7:05 no se lea 7:04 por redondeo.
	var total := int(floor(time_of_day * 60.0 + 0.001))
	return "%02d:%02d" % [floori(total / 60.0) % 24, total % 60]


func _apply_lighting() -> void:
	var light := daylight()
	var elevation := sun_elevation_deg()
	# Que tan cerca del horizonte esta el sol (tonos dorados).
	var dusk := (1.0 - smoothstep(4.0, 22.0, absf(elevation))) * light
	var sun_color: Color = SUN_COLOR[0].lerp(SUN_COLOR[1], dusk)
	var azimuth := sun_azimuth()
	if _sun:
		_sun.rotation = Vector3(-deg_to_rad(maxf(elevation, 2.0)), azimuth, 0.0)
		_sun.light_energy = light * 1.05
		_sun.light_color = sun_color
		_sun.visible = light > 0.01
	var moon_elevation := moon_elevation_deg()
	if _moon:
		_moon.rotation = Vector3(-deg_to_rad(maxf(moon_elevation, 6.0)), -azimuth * 0.7 + PI, 0.0)
		_moon.light_energy = (1.0 - light) * 0.3
		_moon.visible = light < 0.99
	if _env:
		_env.ambient_light_energy = lerpf(0.16, 0.55, light)
		_env.fog_light_color = _blend(FOG_COLOR, light, dusk)
		_env.fog_density = lerpf(0.0055, 0.0009, light)
	if _sky:
		_sky.set_shader_parameter("top_color", _blend(SKY_TOP, light, dusk))
		_sky.set_shader_parameter("horizon_color", _blend(SKY_HORIZON, light, dusk))
		_sky.set_shader_parameter("ground_color", _blend(SKY_GROUND, light, dusk))
		_sky.set_shader_parameter("sun_color", sun_color)
		_sky.set_shader_parameter("sun_direction", direction_from(elevation, azimuth))
		_sky.set_shader_parameter("moon_direction", direction_from(moon_elevation, -azimuth * 0.7 + PI))
		_sky.set_shader_parameter("night", night_factor())
		_sky.set_shader_parameter("dusk", dusk)
		_sky.set_shader_parameter("energy", lerpf(0.42, 1.0, light))
		_sky.set_shader_parameter("moon_phase", moon_phase())


## Angulo horizontal del sol: sale por el este y se pone por el oeste.
func sun_azimuth() -> float:
	var progress := clampf((time_of_day - DAY_START) / (NIGHT_START - DAY_START), 0.0, 1.0)
	return deg_to_rad(lerpf(-100.0, 100.0, progress))


## Altura de la luna en grados: sale al anochecer y se pone al amanecer.
func moon_elevation_deg() -> float:
	var night_len := 24.0 - NIGHT_START + DAY_START
	var into_night := fposmod(time_of_day - NIGHT_START + 1.0, 24.0)
	return sin(clampf(into_night / (night_len + 2.0), 0.0, 1.0) * PI) * MOON_MAX_ELEVATION - 4.0


## Fase de la luna (0 nueva, 0.5 llena): da una vuelta cada 8 dias del juego.
func moon_phase() -> float:
	return fposmod(0.5 + days_passed / 8.0, 1.0) if days_passed > 0 else 0.62


## Direccion hacia un astro, desde su altura (grados) y su angulo horizontal.
static func direction_from(elevation_deg: float, azimuth: float) -> Vector3:
	return Basis.from_euler(Vector3(-deg_to_rad(elevation_deg), azimuth, 0.0)).z


## Mezcla noche -> dia segun light y le suma el tono del atardecer.
func _blend(colors: Array, light: float, dusk: float) -> Color:
	var base: Color = colors[2].lerp(colors[0], light)
	return base.lerp(colors[1], dusk * 0.8)
