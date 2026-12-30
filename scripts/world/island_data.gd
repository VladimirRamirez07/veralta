class_name IslandData
extends RefCounted
## Datos y forma de Isla Veralta. Todo lo que define el terreno vive aqui:
## tamano, nivel del mar, las 6 zonas y la funcion de altura. Es determinista
## (misma semilla, misma isla), asi el terreno, los objetos, el mapa de la
## Fase 3 y las pruebas leen exactamente la misma isla.
##
## Coordenadas en metros. El centro de la isla es (0, 0); el norte es -Z.

const SIZE: float = 1200.0
const CELL: float = 6.0
const SEA_LEVEL: float = 0.0
const SEA_FLOOR: float = -14.0
const SEED: int = 20270101

## Radio medio de la costa y cuanto varia con el angulo.
const COAST_RADIUS: float = 500.0
const COAST_VARIATION: float = 80.0

## Bahia del puerto, al sur (angulo +Z en el plano XZ).
const BAY_ANGLE: float = PI / 2.0
const BAY_DEPTH: float = 55.0
const BAY_WIDTH: float = 0.2

## Poza al pie del acantilado de las cascadas.
const POND_CENTER := Vector2(300.0, -150.0)
const POND_RADIUS: float = 34.0
const POND_LEVEL: float = 7.0

const PEAK_CENTER := Vector2(40.0, -40.0)
const PEAK_HEIGHT: float = 112.0
const PEAK_RADIUS: float = 230.0

const SPAWN := Vector3(-14.0, 0.0, 392.0)

## Puntos de referencia del mundo, en (x, z). Los usan los objetos de la isla
## y, mas adelante, las misiones y el mapa.
const LANDMARKS := {
	"plaza": Vector2(0.0, 400.0),
	"lookout_bosque": Vector2(-340.0, 70.0),
	"lookout_cascadas": Vector2(290.0, -205.0),
	"lookout_costa": Vector2(395.0, 215.0),
	"lighthouse": Vector2(425.0, 60.0),
	"heart": PEAK_CENTER,
	"windmill_1": Vector2(-250.0, -320.0),
	"windmill_2": Vector2(-190.0, -270.0),
	"windmill_3": Vector2(-280.0, -250.0),
	"wreck_1": Vector2(445.0, 150.0),
	"wreck_2": Vector2(430.0, 250.0),
}

## Zonas. "height" es la altura del terreno en el centro (null = la del
## relieve natural), "flat" el radio donde se aplana del todo y "blend" la
## franja de transicion. "tint" colorea la hierba y la roca de la zona.
const ZONES: Array[Dictionary] = [
	{
		"id": "puerto_niebla", "name": "Puerto Niebla",
		"subtitle": "El pueblo pesquero",
		"center": Vector2(0.0, 410.0), "radius": 110.0,
		"height": 3.5, "flat": 70.0, "blend": 60.0,
		"grass": Color(0.5, 0.66, 0.36), "rock": Color(0.6, 0.57, 0.52),
	},
	{
		"id": "bosque", "name": "Bosque de los Susurros",
		"subtitle": "Donde los caminos se pierden",
		"center": Vector2(-300.0, 90.0), "radius": 170.0,
		"height": null, "flat": 0.0, "blend": 0.0,
		"grass": Color(0.32, 0.5, 0.29), "rock": Color(0.47, 0.48, 0.44),
	},
	{
		"id": "cascadas", "name": "Cascadas de Altamira",
		"subtitle": "Piedra roja y agua",
		"center": Vector2(260.0, -250.0), "radius": 140.0,
		"height": 30.0, "flat": 60.0, "blend": 90.0,
		"grass": Color(0.44, 0.58, 0.33), "rock": Color(0.66, 0.38, 0.29),
	},
	{
		"id": "costa", "name": "Costa de los Naufragios",
		"subtitle": "Arena oscura y barcos encallados",
		"center": Vector2(400.0, 140.0), "radius": 130.0,
		"height": 3.2, "flat": 70.0, "blend": 70.0,
		"grass": Color(0.5, 0.58, 0.4), "rock": Color(0.42, 0.43, 0.46),
	},
	{
		"id": "llanos", "name": "Llanos del Viento",
		"subtitle": "Molinos sobre la pradera",
		"center": Vector2(-230.0, -290.0), "radius": 150.0,
		"height": 26.0, "flat": 90.0, "blend": 100.0,
		"grass": Color(0.68, 0.66, 0.38), "rock": Color(0.62, 0.58, 0.5),
	},
	{
		"id": "pico", "name": "Pico Veralta",
		"subtitle": "Sobre las nubes",
		"center": PEAK_CENTER, "radius": 130.0,
		"height": null, "flat": 0.0, "blend": 0.0,
		"grass": Color(0.5, 0.58, 0.42), "rock": Color(0.56, 0.55, 0.58),
	},
]

## Faroles: recargan la linterna y apartan la bruma a su alrededor de noche.
## Cuatro rodean la plaza del pueblo; el resto marca los caminos principales.
const LAMPS: Array[Vector2] = [
	Vector2(11.0, 389.0), Vector2(-11.0, 389.0), Vector2(11.0, 411.0), Vector2(-11.0, 411.0),
	Vector2(0.0, 452.0),
	Vector2(-110.0, 300.0), Vector2(-220.0, 180.0), Vector2(-325.0, 85.0),
	Vector2(120.0, 330.0), Vector2(270.0, 250.0), Vector2(390.0, 160.0), Vector2(410.0, 75.0),
	Vector2(250.0, 40.0), Vector2(302.0, -218.0),
	Vector2(-120.0, 100.0), Vector2(-215.0, -250.0),
	Vector2(20.0, 205.0),
]

static var _noise: FastNoiseLite
static var _coast_noise: FastNoiseLite


static func _ensure_noise() -> void:
	if _noise:
		return
	_noise = FastNoiseLite.new()
	_noise.seed = SEED
	_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_noise.frequency = 0.0045
	_noise.fractal_octaves = 3
	_coast_noise = FastNoiseLite.new()
	_coast_noise.seed = SEED + 7
	_coast_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_coast_noise.frequency = 1.3
	_coast_noise.fractal_octaves = 3


## Radio de la costa en una direccion (angulo en radianes).
static func coast_radius(angle: float) -> float:
	_ensure_noise()
	var bay := BAY_DEPTH * exp(-pow(angle_difference(angle, BAY_ANGLE) / BAY_WIDTH, 2.0))
	return COAST_RADIUS + COAST_VARIATION * _coast_noise.get_noise_2d(cos(angle), sin(angle)) - bay


## Altura del terreno en un punto del mundo (x, z).
static func height_at(x: float, z: float) -> float:
	_ensure_noise()
	var p := Vector2(x, z)
	# Relieve natural: colinas suaves.
	var h := 9.0 + 7.0 * _noise.get_noise_2d(x, z)
	# Zonas que se aplanan a una altura.
	for zone in ZONES:
		if zone.height == null:
			continue
		var d := p.distance_to(zone.center)
		var w := 1.0 - smoothstep(zone.flat, zone.flat + zone.blend, d)
		var target: float = zone.height + 0.6 * _noise.get_noise_2d(x * 3.0, z * 3.0)
		h = lerpf(h, target, w)
	# El bosque tiene lomas un poco mas marcadas.
	var forest: Dictionary = ZONES[1]
	var fw := 1.0 - smoothstep(forest.radius * 0.5, forest.radius, p.distance_to(forest.center))
	h += fw * 6.0 * (_noise.get_noise_2d(x * 2.0 + 300.0, z * 2.0) + 0.5)
	# Poza de las cascadas: hundida bajo la meseta, con paredes de acantilado.
	var dpond := p.distance_to(POND_CENTER)
	var pw := 1.0 - smoothstep(POND_RADIUS, POND_RADIUS + 14.0, dpond)
	h = lerpf(h, POND_LEVEL - 3.0, pw)
	# El pico: un cono que sube hasta PEAK_HEIGHT con pendiente caminable.
	var dp := p.distance_to(PEAK_CENTER)
	var cone := PEAK_HEIGHT * maxf(0.0, 1.0 - dp / PEAK_RADIUS)
	# Crestas: varian con el angulo alrededor del pico y crecen con la altura.
	var around := atan2(z - PEAK_CENTER.y, x - PEAK_CENTER.x)
	var ridges := 4.5 * sin(around * 5.0 + dp * 0.03) + 3.0 * _noise.get_noise_2d(x * 4.0, z * 4.0)
	h = maxf(h, cone + ridges * minf(cone / 25.0, 1.0) * (1.0 - smoothstep(PEAK_HEIGHT - 12.0, PEAK_HEIGHT, cone)))
	# Costa: el terreno baja hacia una playa y luego al fondo del mar.
	var angle := atan2(z, x)
	var edge := coast_radius(angle)
	var r := p.length()
	var beach := 1.2
	if r > edge - 45.0:
		var t := smoothstep(edge - 45.0, edge, r)
		h = lerpf(h, beach, t)
	if r > edge:
		var t2 := smoothstep(edge, edge + 90.0, r)
		h = lerpf(beach, SEA_FLOOR, t2)
	return h


## Normal aproximada del terreno en (x, z), por diferencias finitas.
static func normal_at(x: float, z: float, step: float = CELL) -> Vector3:
	var hx := height_at(x + step, z) - height_at(x - step, z)
	var hz := height_at(x, z + step) - height_at(x, z - step)
	return Vector3(-hx, 2.0 * step, -hz).normalized()


## Pendiente en grados en (x, z).
static func slope_deg(x: float, z: float) -> float:
	return rad_to_deg(acos(clampf(normal_at(x, z).y, -1.0, 1.0)))


## Zona en un punto, o un diccionario vacio si esta fuera de todas (mar o
## campo abierto entre zonas). Gana la zona cuyo centro esta mas cerca en
## proporcion a su radio.
static func zone_at(x: float, z: float) -> Dictionary:
	var p := Vector2(x, z)
	var best: Dictionary = {}
	var best_ratio := 1.0
	for zone in ZONES:
		var ratio: float = p.distance_to(zone.center) / zone.radius
		if ratio < best_ratio:
			best_ratio = ratio
			best = zone
	return best


## Peso de cada zona en un punto, de 0 a 1, para mezclar colores sin bordes
## duros: 1 cerca del centro y baja hasta 0 un poco mas alla del radio.
static func zone_weights(x: float, z: float) -> Array[float]:
	var p := Vector2(x, z)
	var weights: Array[float] = []
	for zone in ZONES:
		var d: float = p.distance_to(zone.center)
		weights.append(1.0 - smoothstep(zone.radius * 0.55, zone.radius * 1.15, d))
	return weights


static func zone_by_id(id: String) -> Dictionary:
	for zone in ZONES:
		if zone.id == id:
			return zone
	return {}


## Punto en el terreno (con altura) de una posicion (x, z).
static func ground_point(x: float, z: float) -> Vector3:
	return Vector3(x, height_at(x, z), z)


## Altura de la superficie del agua en (x, z), o -INF si ahi no hay agua.
## Hay agua donde el terreno queda bajo el mar o bajo la poza de las cascadas.
static func water_level_at(x: float, z: float) -> float:
	var h := height_at(x, z)
	if Vector2(x, z).distance_to(POND_CENTER) < POND_RADIUS + 6.0 and h < POND_LEVEL:
		return POND_LEVEL
	if h < SEA_LEVEL:
		return SEA_LEVEL
	return -INF
