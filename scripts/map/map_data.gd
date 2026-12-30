class_name MapData
extends RefCounted
## Lo que Lia ya dibujo del mapa: una grilla de la isla con las celdas
## exploradas y los marcadores que puso el jugador. No sabe nada de pantallas;
## el mapa en pantalla, la bruma de la Fase 4 y el guardado leen de aqui.

signal revealed_changed
signal markers_changed

const GRID: int = 128
## Radio que Lia dibuja a su alrededor al caminar, en metros.
const REVEAL_RADIUS: float = 55.0
const MAX_MARKERS: int = 20

enum MarkerType { TREASURE, QUEST, DANGER, INTEREST }

const MARKER_NAMES := {
	MarkerType.TREASURE: "Tesoro",
	MarkerType.QUEST: "Misión",
	MarkerType.DANGER: "Peligro",
	MarkerType.INTEREST: "Punto de interés",
}

## 255 = celda dibujada, 0 = en blanco.
var revealed: PackedByteArray
## 1 = la celda es tierra firme (solo esas cuentan para el porcentaje).
var land: PackedByteArray
var land_cells: int = 0
var revealed_land: int = 0
## Cada marcador: {"type": MarkerType, "pos": Vector2 (x, z en el mundo)}.
var markers: Array[Dictionary] = []


func _init() -> void:
	revealed.resize(GRID * GRID)
	land.resize(GRID * GRID)
	for j in GRID:
		for i in GRID:
			var c := cell_center(i, j)
			if IslandData.height_at(c.x, c.y) > IslandData.SEA_LEVEL + 0.3:
				land[j * GRID + i] = 1
				land_cells += 1


static func cell_size() -> float:
	return IslandData.SIZE / GRID


static func world_to_cell(x: float, z: float) -> Vector2i:
	var half := IslandData.SIZE / 2.0
	return Vector2i(floori((x + half) / cell_size()), floori((z + half) / cell_size()))


static func cell_center(i: int, j: int) -> Vector2:
	var half := IslandData.SIZE / 2.0
	return Vector2(-half + (i + 0.5) * cell_size(), -half + (j + 0.5) * cell_size())


## Posicion del mundo (x, z) a coordenadas normalizadas del mapa (0 a 1, norte arriba).
static func world_to_uv(x: float, z: float) -> Vector2:
	var half := IslandData.SIZE / 2.0
	return Vector2((x + half) / IslandData.SIZE, (z + half) / IslandData.SIZE)


static func uv_to_world(uv: Vector2) -> Vector2:
	var half := IslandData.SIZE / 2.0
	return Vector2(uv.x * IslandData.SIZE - half, uv.y * IslandData.SIZE - half)


## Dibuja el mapa alrededor de un punto. Devuelve cuantas celdas nuevas se dibujaron.
func reveal(x: float, z: float, radius: float = REVEAL_RADIUS) -> int:
	var center := world_to_cell(x, z)
	var r_cells := int(ceil(radius / cell_size()))
	var added := 0
	for dj in range(-r_cells, r_cells + 1):
		for di in range(-r_cells, r_cells + 1):
			var i := center.x + di
			var j := center.y + dj
			if i < 0 or j < 0 or i >= GRID or j >= GRID:
				continue
			var k := j * GRID + i
			if revealed[k] == 255:
				continue
			if cell_center(i, j).distance_to(Vector2(x, z)) > radius:
				continue
			revealed[k] = 255
			added += 1
			if land[k] == 1:
				revealed_land += 1
	if added > 0:
		revealed_changed.emit()
	return added


func is_revealed(x: float, z: float) -> bool:
	var c := world_to_cell(x, z)
	if c.x < 0 or c.y < 0 or c.x >= GRID or c.y >= GRID:
		return false
	return revealed[c.y * GRID + c.x] == 255


## Fraccion de la tierra firme ya dibujada, de 0 a 1.
func explored_ratio() -> float:
	return float(revealed_land) / maxf(land_cells, 1)


func add_marker(type: int, pos: Vector2) -> bool:
	if markers.size() >= MAX_MARKERS:
		return false
	markers.append({"type": type, "pos": pos})
	markers_changed.emit()
	return true


## Quita el marcador mas cercano a pos dentro de radius metros.
func remove_marker_near(pos: Vector2, radius: float) -> bool:
	var best := -1
	var best_d := radius
	for k in markers.size():
		var d: float = markers[k].pos.distance_to(pos)
		if d <= best_d:
			best_d = d
			best = k
	if best == -1:
		return false
	markers.remove_at(best)
	markers_changed.emit()
	return true


func to_dict() -> Dictionary:
	var list := []
	for m in markers:
		list.append({"type": m.type, "x": m.pos.x, "z": m.pos.y})
	return {"revealed": Marshalls.raw_to_base64(revealed.compress(FileAccess.COMPRESSION_DEFLATE)), "markers": list}


func from_dict(data: Dictionary) -> void:
	var raw := Marshalls.base64_to_raw(str(data.get("revealed", "")))
	var unpacked := raw.decompress(GRID * GRID, FileAccess.COMPRESSION_DEFLATE) if raw.size() > 0 else PackedByteArray()
	if unpacked.size() == GRID * GRID:
		revealed = unpacked
	revealed_land = 0
	for k in revealed.size():
		if revealed[k] == 255 and land[k] == 1:
			revealed_land += 1
	markers.clear()
	for m in data.get("markers", []):
		markers.append({"type": int(m.type), "pos": Vector2(float(m.x), float(m.z))})
	revealed_changed.emit()
	markers_changed.emit()
