class_name ClimbRocks
extends Node3D
## Rocas escalables: bloques de piedra con presas pintadas de ocre, que son
## las que Lia puede subir con los guantes. Tambien arma el risco desde donde
## se planea al mirador de la costa y el islote del engranaje en el mar.
## Todo lo que se escala va en el grupo "climbable".

const ROCK_COLOR := Color(0.55, 0.5, 0.46)
const ROCK_DARK := Color(0.42, 0.38, 0.35)
const MARK_COLOR := Color(0.86, 0.58, 0.24)

## Rocas sueltas: centro (x, z), tamano y si se apoya en el terreno o en el mar.
## Las que tienen "item" llevan algo arriba (lo coloca Collectibles).
const ROCKS := {
	"gear_llanos": {"center": Vector2(-305.0, -232.0), "size": Vector3(6.0, 8.0, 6.0), "base": "terrain"},
	"gear_islet": {"angle": 0.32, "offshore": 26.0, "size": Vector3(7.0, 2.2, 7.0), "base": "sea"},
	"practice_pueblo": {"center": Vector2(-62.0, 352.0), "size": Vector3(5.0, 4.5, 4.0), "base": "terrain"},
}

var bodies: Dictionary = {}

static var _base_cache: Dictionary = {}


func _ready() -> void:
	for id in ROCKS:
		var def: Dictionary = ROCKS[id]
		var size: Vector3 = def.size
		var c := base_center(id)
		bodies[id] = build_rock(self, id.to_pascal_case(), Vector2(c.x, c.z), Vector2(size.x, size.z), c.y, top_point(id).y, true)
	# El risco de la costa: alto, escalable, frente al mirador.
	var cc := LookoutData.cliff_center()
	var half: float = LookoutData.COSTA_CLIFF.half
	bodies["costa_cliff"] = build_rock(self, "CostaCliff", cc, Vector2(half, half) * 2.0, _min_ground(cc, half) - 1.0, LookoutData.cliff_top(), true)


## Centro de la base de una roca (su cara inferior, enterrada un metro).
static func base_center(id: String) -> Vector3:
	if not _base_cache.has(id):
		_base_cache[id] = _compute_base(id)
	return _base_cache[id]


static func _compute_base(id: String) -> Vector3:
	var def: Dictionary = ROCKS[id]
	var size: Vector3 = def.size
	if def.base == "sea":
		var a: float = def.angle
		var r: float = IslandData.coast_radius(a) + float(def.offshore)
		var c := Vector2(cos(a), sin(a)) * r
		return Vector3(c.x, _min_ground(c, size.x * 0.5) - 1.0, c.y)
	var p: Vector2 = def.center
	return Vector3(p.x, _min_ground(p, size.x * 0.5) - 1.0, p.y)


## Punto encima de una roca, en el centro de su cara superior.
static func top_point(id: String) -> Vector3:
	var def: Dictionary = ROCKS[id]
	var size: Vector3 = def.size
	var base := base_center(id)
	if def.base == "sea":
		return Vector3(base.x, IslandData.SEA_LEVEL + size.y, base.z)
	return Vector3(base.x, _max_ground(Vector2(base.x, base.z), size.x * 0.5) + size.y, base.z)


static func _min_ground(c: Vector2, half: float) -> float:
	var low := INF
	for i in 5:
		for j in 5:
			low = minf(low, IslandData.height_at(c.x - half + half * i * 0.5, c.y - half + half * j * 0.5))
	return low


static func _max_ground(c: Vector2, half: float) -> float:
	var high := -INF
	for i in 5:
		for j in 5:
			high = maxf(high, IslandData.height_at(c.x - half + half * i * 0.5, c.y - half + half * j * 0.5))
	return high


## Arma un bloque de roca de base `footprint` entre las alturas bottom y top.
static func build_rock(parent: Node3D, node_name: String, center: Vector2, footprint: Vector2, bottom: float, top: float, climbable: bool) -> StaticBody3D:
	var full := Vector3(footprint.x, top - bottom, footprint.y)
	var body := StaticBody3D.new()
	body.name = node_name
	body.position = Vector3(center.x, (top + bottom) * 0.5, center.y)
	if climbable:
		body.add_to_group("climbable")
	parent.add_child(body)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = full
	shape.shape = box
	body.add_child(shape)
	var mesh := MeshInstance3D.new()
	mesh.mesh = rock_mesh(full, climbable)
	body.add_child(mesh)
	return body


## Malla de la roca: bloque con un borde superior mas oscuro y, si se puede
## escalar, presas ocres en las cuatro caras.
static func rock_mesh(size: Vector3, marks: bool) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_box(st, Vector3.ZERO, size, ROCK_COLOR)
	_add_box(st, Vector3(0, size.y * 0.5 - 0.15, 0), Vector3(size.x + 0.2, 0.3, size.z + 0.2), ROCK_DARK)
	if marks:
		var rng := RandomNumberGenerator.new()
		rng.seed = int(size.x * 1000.0 + size.y * 100.0 + size.z)
		for face in 4:
			var normal: Vector3 = [Vector3.FORWARD, Vector3.BACK, Vector3.LEFT, Vector3.RIGHT][face]
			var width := size.x if face < 2 else size.z
			var depth := size.z if face < 2 else size.x
			var tangent := Vector3.RIGHT if face < 2 else Vector3.BACK
			var rows := int(size.y / 0.9)
			for row in rows:
				for k in 3:
					var u := (rng.randf() - 0.5) * (width - 0.8)
					var v := -size.y * 0.5 + 0.6 + row * 0.9 + rng.randf() * 0.3
					var center := normal * (depth * 0.5 + 0.04) + tangent * u + Vector3.UP * v
					_add_box(st, center, Vector3(0.28, 0.16, 0.28), MARK_COLOR)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 1.0
	var mesh := st.commit()
	mesh.surface_set_material(0, mat)
	return mesh


static func _add_box(st: SurfaceTool, c: Vector3, s: Vector3, color: Color) -> void:
	var h := s * 0.5
	var corners := [
		c + Vector3(-h.x, -h.y, -h.z), c + Vector3(h.x, -h.y, -h.z), c + Vector3(h.x, h.y, -h.z), c + Vector3(-h.x, h.y, -h.z),
		c + Vector3(-h.x, -h.y, h.z), c + Vector3(h.x, -h.y, h.z), c + Vector3(h.x, h.y, h.z), c + Vector3(-h.x, h.y, h.z),
	]
	var faces := [[0, 1, 2, 3], [4, 5, 6, 7], [0, 3, 7, 4], [1, 2, 6, 5], [3, 2, 6, 7], [0, 1, 5, 4]]
	var normals := [Vector3.FORWARD, Vector3.BACK, Vector3.LEFT, Vector3.RIGHT, Vector3.UP, Vector3.DOWN]
	for k in 6:
		var f: Array = faces[k]
		var n: Vector3 = normals[k]
		var a: Vector3 = corners[f[0]]
		var b: Vector3 = corners[f[1]]
		var cc: Vector3 = corners[f[2]]
		var d: Vector3 = corners[f[3]]
		# Godot dibuja la cara de frente cuando los vertices giran en sentido horario.
		if (b - a).cross(cc - a).dot(n) > 0.0:
			var t := b
			b = d
			d = t
		st.set_color(color)
		st.set_normal(n)
		for v in [a, b, cc, a, cc, d]:
			st.add_vertex(v)


## El punto (x, z) cae sobre alguna roca suelta.
static func blocks(p: Vector2, margin: float = 2.5) -> bool:
	for id in ROCKS:
		var c := base_center(id)
		var size: Vector3 = ROCKS[id].size
		if absf(p.x - c.x) < size.x * 0.5 + margin and absf(p.y - c.z) < size.z * 0.5 + margin:
			return true
	return false
