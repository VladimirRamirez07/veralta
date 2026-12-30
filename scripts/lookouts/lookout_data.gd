class_name LookoutData
extends RefCounted
## Los tres miradores antiguos. Cada uno es una torre sobre una plataforma de
## piedra con un acertijo de luz encima. La plataforma decide como se llega:
## el del bosque tiene rampa, el de las cascadas hay que escalarlo y el de la
## costa solo se alcanza planeando desde un risco cercano.
##
## El acertijo es una grilla de 5 x 5 celdas alrededor de la torre (la celda
## 0,0). Un rayo de luz sale del brasero, rebota en los espejos (cada uno se
## gira entre "/" y "\") y tiene que llegar a la torre. Una compuerta de
## cristal corta el rayo salvo que Kiko este parado sobre la placa.

## Lado de cada celda de la grilla, en metros.
const CELL: float = 4.0
## Indice maximo de celda: la grilla va de -GRID a GRID.
const GRID: int = 2
## Mitad del lado de la plataforma.
const HALF: float = 10.5
## Altura del rayo sobre la plataforma.
const BEAM_HEIGHT: float = 1.4
## Separacion libre de arboles y objetos alrededor del centro.
const CLEAR_RADIUS: float = 30.0

const LOOKOUTS := {
	"lookout_bosque": {
		"name": "Mirador del Bosque",
		"zone": "bosque",
		"raise": 0.6,
		"access": "ramp",
		"climbable": false,
		"tool": "gloves",
		"source": {"cell": Vector2i(2, -2), "dir": Vector2i(-1, 0)},
		"mirrors": [
			{"cell": Vector2i(1, -2), "solution": 0, "start": 1},
			{"cell": Vector2i(1, 0), "solution": 0, "start": 1},
			{"cell": Vector2i(-1, 1), "solution": 1, "start": 0},
		],
	},
	"lookout_cascadas": {
		"name": "Mirador de las Cascadas",
		"zone": "cascadas",
		"raise": 6.0,
		"access": "climb",
		"climbable": true,
		"tool": "glider",
		"source": {"cell": Vector2i(2, 2), "dir": Vector2i(-1, 0)},
		"mirrors": [
			{"cell": Vector2i(1, 2), "solution": 1, "start": 0},
			{"cell": Vector2i(1, 0), "solution": 1, "start": 0},
			{"cell": Vector2i(-1, 2), "solution": 0, "start": 1},
			{"cell": Vector2i(-1, -1), "solution": 1, "start": 0},
		],
		"gate": Vector2i(1, 1),
		"plate": Vector2i(-2, -2),
	},
	"lookout_costa": {
		"name": "Mirador de la Costa",
		"zone": "costa",
		"raise": 9.0,
		"access": "glide",
		"climbable": false,
		"tool": "lens",
		"source": {"cell": Vector2i(2, -2), "dir": Vector2i(0, 1)},
		"mirrors": [
			{"cell": Vector2i(2, -1), "solution": 0, "start": 1},
			{"cell": Vector2i(1, -1), "solution": 0, "start": 1},
			{"cell": Vector2i(1, 1), "solution": 0, "start": 1},
			{"cell": Vector2i(0, 1), "solution": 1, "start": 0},
			{"cell": Vector2i(-1, -1), "solution": 0, "start": 0},
		],
		"gate": Vector2i(1, 0),
		"plate": Vector2i(-2, 2),
	},
}

## El risco desde donde se planea al mirador de la costa: direccion desde el
## centro, distancia de su centro y cuanto mas alto queda que la plataforma.
const COSTA_CLIFF := {"dir": Vector2(-0.6, -0.8), "distance": 27.0, "half": 3.5, "above": 5.0}

static var _base_cache: Dictionary = {}


static func ids() -> Array:
	return LOOKOUTS.keys()


static func center(id: String) -> Vector2:
	return IslandData.LANDMARKS[id]


## Altura del terreno mas alto bajo la plataforma.
static func base_height(id: String) -> float:
	if _base_cache.has(id):
		return _base_cache[id]
	var c := center(id)
	var top := -INF
	for i in 9:
		for j in 9:
			var x := c.x - HALF + 2.0 * HALF * i / 8.0
			var z := c.y - HALF + 2.0 * HALF * j / 8.0
			top = maxf(top, IslandData.height_at(x, z))
	_base_cache[id] = top
	return top


## Altura de la superficie de la plataforma.
static func top_height(id: String) -> float:
	return base_height(id) + float(LOOKOUTS[id].raise)


## Punto del mundo del centro de una celda, a ras de la plataforma.
static func cell_point(id: String, cell: Vector2i) -> Vector3:
	var c := center(id)
	return Vector3(c.x + cell.x * CELL, top_height(id), c.y + cell.y * CELL)


## Centro del risco de la costa, en (x, z).
static func cliff_center() -> Vector2:
	var c := center("lookout_costa")
	var d: Vector2 = COSTA_CLIFF.dir
	return c + d.normalized() * float(COSTA_CLIFF.distance)


static func cliff_top() -> float:
	return top_height("lookout_costa") + float(COSTA_CLIFF.above)


## El punto (x, z) cae sobre una plataforma, una rampa o el risco.
static func blocks(p: Vector2, margin: float = 3.0) -> bool:
	for id in LOOKOUTS:
		var c := center(id)
		if absf(p.x - c.x) < HALF + margin and absf(p.y - c.y) < HALF + margin:
			return true
		if LOOKOUTS[id].access == "ramp" and p.distance_to(c + Vector2(HALF + 6.0, 0.0)) < 8.0 + margin:
			return true
	var cc := cliff_center()
	var h: float = COSTA_CLIFF.half
	return absf(p.x - cc.x) < h + margin and absf(p.y - cc.y) < h + margin


## Refleja una direccion en un espejo. 0 es "/" y 1 es "\".
static func reflect(dir: Vector2i, state: int) -> Vector2i:
	if state == 0:
		return Vector2i(-dir.y, -dir.x)
	return Vector2i(dir.y, dir.x)


## Recorre el rayo: devuelve las celdas por las que pasa (empezando en el
## brasero) y si llega a la torre. mirror_states va por indice de espejo.
static func trace(id: String, mirror_states: Array, gate_open: bool) -> Dictionary:
	var def: Dictionary = LOOKOUTS[id]
	var cell: Vector2i = def.source.cell
	var dir: Vector2i = def.source.dir
	var path: Array[Vector2i] = [cell]
	var mirror_at := {}
	for k in def.mirrors.size():
		mirror_at[def.mirrors[k].cell] = k
	for step in 40:
		cell += dir
		if absi(cell.x) > GRID or absi(cell.y) > GRID:
			path.append(cell)
			return {"path": path, "solved": false, "blocked": false}
		path.append(cell)
		if cell == Vector2i.ZERO:
			return {"path": path, "solved": true, "blocked": false}
		if def.has("gate") and cell == def.gate and not gate_open:
			return {"path": path, "solved": false, "blocked": true}
		if mirror_at.has(cell):
			dir = reflect(dir, int(mirror_states[mirror_at[cell]]))
	return {"path": path, "solved": false, "blocked": false}


static func solution(id: String) -> Array:
	var out := []
	for m in LOOKOUTS[id].mirrors:
		out.append(int(m.solution))
	return out


static func start_states(id: String) -> Array:
	var out := []
	for m in LOOKOUTS[id].mirrors:
		out.append(int(m.start))
	return out
