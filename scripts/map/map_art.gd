class_name MapArt
extends RefCounted
## Dibuja la isla completa como un mapa de papel y lapiz: agua con rayado
## cerca de la costa, linea de costa en tinta, curvas de nivel, la poza, los
## arboles y el pueblo. La pantalla del mapa lo tapa con papel en blanco
## donde Lia todavia no estuvo.

const PAPER := Color(0.94, 0.89, 0.78)
const PAPER_DARK := Color(0.86, 0.79, 0.65)
const WATER := Color(0.8, 0.85, 0.83)
const WATER_DEEP := Color(0.72, 0.79, 0.79)
const INK := Color(0.3, 0.22, 0.15)
const CONTOUR := Color(0.56, 0.43, 0.3)
const TREE_INK := Color(0.36, 0.42, 0.28)
const POND := Color(0.66, 0.78, 0.8)

## Metros entre curvas de nivel, y cada cuantas una curva va mas marcada.
const CONTOUR_STEP: float = 12.0
const CONTOUR_MAJOR: int = 4


## Construye la imagen del mapa. terrain aporta la grilla de alturas ya
## calculada; trees y houses son posiciones del mundo para los simbolos.
static func build(terrain: IslandTerrain, size: int, trees: PackedVector3Array, houses: PackedVector3Array) -> Image:
	var heights := _sample(terrain, size)
	var img := Image.create(size, size, false, Image.FORMAT_RGB8)
	var px_m := IslandData.SIZE / size
	for y in size:
		for x in size:
			var h := heights[y * size + x]
			var world := MapData.uv_to_world(Vector2((x + 0.5) / size, (y + 0.5) / size))
			var color: Color
			if h < IslandData.SEA_LEVEL:
				color = WATER.lerp(WATER_DEEP, clampf(-h / 12.0, 0.0, 1.0))
				# Rayado diagonal en el agua cerca de la costa.
				if h > -5.0 and (x + y) % 5 == 0:
					color = color.lerp(INK, 0.22)
			elif world.distance_to(IslandData.POND_CENTER) < IslandData.POND_RADIUS + 4.0 and h < IslandData.POND_LEVEL:
				color = POND
			else:
				color = PAPER
				# Las alturas mayores llevan un tono de papel apenas mas oscuro.
				color = color.lerp(PAPER_DARK, clampf(h / 140.0, 0.0, 0.6))
				var level := floori(h / CONTOUR_STEP)
				if level > 0 and (_level_at(heights, size, x + 1, y) != level or _level_at(heights, size, x, y + 1) != level):
					var major := level % CONTOUR_MAJOR == 0
					color = color.lerp(CONTOUR, 0.75 if major else 0.4)
			img.set_pixel(x, y, color)
	# Linea de costa: tierra con algun vecino de agua.
	for y in range(1, size - 1):
		for x in range(1, size - 1):
			if heights[y * size + x] >= IslandData.SEA_LEVEL and (heights[y * size + x + 1] < 0.0 or heights[y * size + x - 1] < 0.0 or heights[(y + 1) * size + x] < 0.0 or heights[(y - 1) * size + x] < 0.0):
				img.set_pixel(x, y, INK)
	for t in trees:
		_tree_mark(img, MapData.world_to_uv(t.x, t.z) * size)
	for hs in houses:
		_house_mark(img, MapData.world_to_uv(hs.x, hs.z) * size, maxi(2, roundi(6.0 / px_m)))
	_paper_grain(img)
	return img


static func _sample(terrain: IslandTerrain, size: int) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(size * size)
	var cells := terrain.cells
	for y in size:
		var gy := (y + 0.5) / size * cells
		var j := mini(int(gy), cells - 1)
		var fy := gy - j
		for x in size:
			var gx := (x + 0.5) / size * cells
			var i := mini(int(gx), cells - 1)
			var fx := gx - i
			var top := lerpf(terrain.grid_height(i, j), terrain.grid_height(i + 1, j), fx)
			var bottom := lerpf(terrain.grid_height(i, j + 1), terrain.grid_height(i + 1, j + 1), fx)
			out[y * size + x] = lerpf(top, bottom, fy)
	return out


static func _level_at(heights: PackedFloat32Array, size: int, x: int, y: int) -> int:
	if x >= size or y >= size:
		return -999
	return floori(heights[y * size + x] / CONTOUR_STEP)


## Pequena marca de arbol: una "v" invertida de tres pixeles.
static func _tree_mark(img: Image, p: Vector2) -> void:
	var x := int(p.x)
	var y := int(p.y)
	for o in [Vector2i(0, -1), Vector2i(-1, 0), Vector2i(1, 0)]:
		var px: int = x + o.x
		var py: int = y + o.y
		if px >= 0 and py >= 0 and px < img.get_width() and py < img.get_height():
			img.set_pixel(px, py, img.get_pixel(px, py).lerp(TREE_INK, 0.7))


static func _house_mark(img: Image, p: Vector2, side: int) -> void:
	var half: int = floori(side / 2.0)
	for dy in range(-half, half + 1):
		for dx in range(-half, half + 1):
			var px := int(p.x) + dx
			var py := int(p.y) + dy
			if px >= 0 and py >= 0 and px < img.get_width() and py < img.get_height():
				img.set_pixel(px, py, INK)


## Grano del papel y bordes un poco mas oscuros.
static func _paper_grain(img: Image) -> void:
	var size := img.get_width()
	var rng := RandomNumberGenerator.new()
	rng.seed = IslandData.SEED
	for y in size:
		for x in size:
			var c := img.get_pixel(x, y)
			var grain := rng.randf_range(-0.025, 0.025)
			var edge := Vector2(x, y).distance_to(Vector2(size, size) / 2.0) / (size * 0.72)
			var dark := clampf(edge - 0.6, 0.0, 0.4) * 0.35
			img.set_pixel(x, y, Color(c.r + grain - dark, c.g + grain - dark, c.b + grain * 0.8 - dark))
