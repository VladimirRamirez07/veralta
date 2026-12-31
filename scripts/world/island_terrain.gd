class_name IslandTerrain
extends Node3D
## Construye el terreno low-poly de la isla a partir de IslandData: una malla
## de triangulos con sombreado plano y color por vertice, partida en bloques
## para que la camara solo dibuje lo que ve, y una colision exacta por bloque.

signal built

## Celdas por lado de cada bloque.
const CHUNK_CELLS: int = 25

const SAND := Color(0.86, 0.78, 0.56)
const DARK_SAND := Color(0.42, 0.4, 0.38)
const SEA_BED := Color(0.55, 0.52, 0.42)
const SNOW := Color(0.93, 0.94, 0.96)
const DEFAULT_GRASS := Color(0.47, 0.63, 0.35)
const DEFAULT_ROCK := Color(0.58, 0.56, 0.53)
const ROCK_SLOPE_DEG: float = 38.0
const SNOW_HEIGHT: float = 92.0
const SAND_HEIGHT: float = 2.0

var cells: int
var chunk_count: int
var _heights: PackedFloat32Array
var _material: ShaderMaterial


func _ready() -> void:
	build()


func build() -> void:
	cells = int(IslandData.SIZE / IslandData.CELL)
	chunk_count = int(ceil(float(cells) / CHUNK_CELLS))
	_sample_heights()
	_material = WorldMaterials.terrain()
	for cz in chunk_count:
		for cx in chunk_count:
			_build_chunk(cx, cz)
	built.emit()


## Altura de un vertice de la grilla (i, j), ya calculada.
func grid_height(i: int, j: int) -> float:
	return _heights[j * (cells + 1) + i]


func grid_to_world(i: int, j: int) -> Vector3:
	var half := IslandData.SIZE / 2.0
	return Vector3(-half + i * IslandData.CELL, grid_height(i, j), -half + j * IslandData.CELL)


## Altura exacta de la malla en (x, z): la misma cara plana que se dibuja,
## con la diagonal alternada de cada celda. Mas barata que IslandData.height_at.
func surface_height(x: float, z: float) -> float:
	var half := IslandData.SIZE / 2.0
	var gx := clampf((x + half) / IslandData.CELL, 0.0, cells - 0.001)
	var gz := clampf((z + half) / IslandData.CELL, 0.0, cells - 0.001)
	var i := int(gx)
	var j := int(gz)
	var fx := gx - i
	var fz := gz - j
	var a := grid_height(i, j)
	var b := grid_height(i + 1, j)
	var c := grid_height(i, j + 1)
	var d := grid_height(i + 1, j + 1)
	if (i + j) % 2 == 0:
		if fx > fz:
			return a + (b - a) * fx + (d - b) * fz
		return a + (d - c) * fx + (c - a) * fz
	if fx + fz < 1.0:
		return a + (b - a) * fx + (c - a) * fz
	return d + (c - d) * (1.0 - fx) + (b - d) * (1.0 - fz)


## Pendiente en grados de la cara de la malla en (x, z).
func surface_slope_deg(x: float, z: float) -> float:
	var e := 0.25
	var hx := surface_height(x + e, z) - surface_height(x - e, z)
	var hz := surface_height(x, z + e) - surface_height(x, z - e)
	var n := Vector3(-hx, 2.0 * e, -hz).normalized()
	return rad_to_deg(acos(clampf(n.y, -1.0, 1.0)))


## Color de la hierba en (x, z): la mezcla de los tonos de las zonas cercanas,
## y hacia lo alto se va mezclando con la roca, igual que el terreno.
static func grass_color_at(x: float, z: float, h: float) -> Color:
	var weights := IslandData.zone_weights(x, z)
	var grass := DEFAULT_GRASS
	var rock := DEFAULT_ROCK
	for k in weights.size():
		var w := weights[k]
		if w <= 0.0:
			continue
		grass = grass.lerp(IslandData.ZONES[k].grass, w)
		rock = rock.lerp(IslandData.ZONES[k].rock, w)
	if h > 55.0:
		grass = grass.lerp(rock, clampf((h - 55.0) / 30.0, 0.0, 1.0))
	return grass


func _sample_heights() -> void:
	var n := cells + 1
	_heights.resize(n * n)
	var half := IslandData.SIZE / 2.0
	for j in n:
		for i in n:
			_heights[j * n + i] = IslandData.height_at(-half + i * IslandData.CELL, -half + j * IslandData.CELL)


func _build_chunk(cx: int, cz: int) -> void:
	var i0 := cx * CHUNK_CELLS
	var j0 := cz * CHUNK_CELLS
	var i1 := mini(i0 + CHUNK_CELLS, cells)
	var j1 := mini(j0 + CHUNK_CELLS, cells)
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var all_under_sea := true
	for j in range(j0, j1):
		for i in range(i0, i1):
			var a := grid_to_world(i, j)
			var b := grid_to_world(i + 1, j)
			var c := grid_to_world(i, j + 1)
			var d := grid_to_world(i + 1, j + 1)
			if maxf(maxf(a.y, b.y), maxf(c.y, d.y)) > IslandData.SEA_LEVEL - 4.0:
				all_under_sea = false
			# La diagonal alterna para que el relieve no quede peinado en una direccion.
			if (i + j) % 2 == 0:
				_add_triangle(verts, normals, colors, a, b, d)
				_add_triangle(verts, normals, colors, a, d, c)
			else:
				_add_triangle(verts, normals, colors, a, b, c)
				_add_triangle(verts, normals, colors, b, d, c)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, _material)
	var body := StaticBody3D.new()
	body.name = "Chunk_%d_%d" % [cx, cz]
	body.collision_layer = 1
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	# Los bloques del fondo marino no proyectan sombra.
	if all_under_sea:
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.add_child(instance)
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = false
	shape.set_faces(verts)
	var collision := CollisionShape3D.new()
	collision.shape = shape
	body.add_child(collision)
	add_child(body)


func _add_triangle(verts: PackedVector3Array, normals: PackedVector3Array, colors: PackedColorArray, a: Vector3, b: Vector3, c: Vector3) -> void:
	# Orden antihorario visto desde arriba, para que la cara mire hacia +Y.
	var n := (c - a).cross(b - a).normalized()
	if n.y < 0.0:
		var t := b
		b = c
		c = t
		n = -n
	var color := _triangle_color(a, b, c, n)
	verts.append(a)
	verts.append(b)
	verts.append(c)
	for k in 3:
		normals.append(n)
		colors.append(color)


func _triangle_color(a: Vector3, b: Vector3, c: Vector3, n: Vector3) -> Color:
	var center := (a + b + c) / 3.0
	# Mezcla suave de los colores de las zonas cercanas.
	var weights := IslandData.zone_weights(center.x, center.z)
	var grass := DEFAULT_GRASS
	var rock := DEFAULT_ROCK
	var dark_sand_weight := 0.0
	for k in weights.size():
		var w := weights[k]
		if w <= 0.0:
			continue
		var z_data: Dictionary = IslandData.ZONES[k]
		grass = grass.lerp(z_data.grass, w)
		rock = rock.lerp(z_data.rock, w)
		if z_data.id == "costa":
			dark_sand_weight = w
	var slope := rad_to_deg(acos(clampf(n.y, -1.0, 1.0)))
	var color: Color
	if center.y < IslandData.SEA_LEVEL - 0.5:
		color = SEA_BED.lerp(Color(0.3, 0.38, 0.42), clampf(-center.y / 12.0, 0.0, 1.0))
	elif center.y < SAND_HEIGHT:
		color = SAND.lerp(DARK_SAND, dark_sand_weight)
	elif slope > ROCK_SLOPE_DEG:
		color = rock
	elif center.y > SNOW_HEIGHT:
		color = rock.lerp(SNOW, clampf((center.y - SNOW_HEIGHT) / 12.0, 0.0, 1.0))
	elif center.y > 55.0:
		color = grass.lerp(rock, clampf((center.y - 55.0) / 30.0, 0.0, 1.0))
	else:
		color = grass
	# Variacion leve por triangulo, el sello del low-poly.
	var jitter := (fposmod(sin(center.x * 12.9898 + center.z * 78.233) * 43758.5453, 1.0) - 0.5) * 0.06
	return Color(color.r + jitter, color.g + jitter, color.b + jitter * 0.6)
