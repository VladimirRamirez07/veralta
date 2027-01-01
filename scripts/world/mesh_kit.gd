class_name MeshKit
extends RefCounted
## Junta muchas piezas simples (cajas, cilindros, triangulos) en un solo mesh
## con colores por vertice. Asi una casa entera con sus ventanas, vigas y tejas
## se dibuja con una sola llamada en lugar de cientos.
##
## El canal alfa del color dice de que material es cada pieza; el shader
## shaders/props.gdshader le agrega el detalle (vetas de madera, bloques de
## piedra, revoque, tejas) sin texturas pintadas a mano.

const PLASTER := 1.0
const WOOD := 0.85
const MASONRY := 0.7
const TILE := 0.55
const METAL := 0.4
const CLOTH := 0.25
const PLAIN := 0.1

var _st := SurfaceTool.new()
var _count: int = 0
var _rng := RandomNumberGenerator.new()
## Cuanto varia el tono de cada pieza (da el aspecto hecho a mano).
var variation: float = 0.05


func _init(seed_value: int = 1) -> void:
	_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_rng.seed = seed_value


func is_empty() -> bool:
	return _count == 0


func vertex_count() -> int:
	return _count


## Color con el tipo de material en alfa y una variacion leve de tono.
func tone(color: Color, kind: float, jitter: bool = true) -> Color:
	var c := color
	if jitter and variation > 0.0:
		var f := 1.0 + _rng.randf_range(-variation, variation)
		c = Color(clampf(c.r * f, 0.0, 1.0), clampf(c.g * f, 0.0, 1.0), clampf(c.b * f, 0.0, 1.0))
	c.a = kind
	return c


## Caja centrada en el origen del xform.
func box(xform: Transform3D, size: Vector3, color: Color, kind: float = PLAIN) -> void:
	var h := size * 0.5
	var c := tone(color, kind)
	var corners := [
		Vector3(-h.x, -h.y, -h.z), Vector3(h.x, -h.y, -h.z), Vector3(h.x, h.y, -h.z), Vector3(-h.x, h.y, -h.z),
		Vector3(-h.x, -h.y, h.z), Vector3(h.x, -h.y, h.z), Vector3(h.x, h.y, h.z), Vector3(-h.x, h.y, h.z),
	]
	var faces := [
		[4, 5, 6, 7, Vector3.BACK], [1, 0, 3, 2, Vector3.FORWARD], [5, 1, 2, 6, Vector3.RIGHT],
		[0, 4, 7, 3, Vector3.LEFT], [7, 6, 2, 3, Vector3.UP], [0, 1, 5, 4, Vector3.DOWN],
	]
	for f in faces:
		var n: Vector3 = (xform.basis * (f[4] as Vector3)).normalized()
		_quad(xform * (corners[f[0]] as Vector3), xform * (corners[f[1]] as Vector3), xform * (corners[f[2]] as Vector3), xform * (corners[f[3]] as Vector3), n, c)


## Caja con su centro en pos (sin rotar).
func block(pos: Vector3, size: Vector3, color: Color, kind: float = PLAIN) -> void:
	box(Transform3D(Basis(), pos), size, color, kind)


## Cilindro o tronco de cono con la base en el origen del xform y el eje en +Y.
func cylinder(xform: Transform3D, bottom: float, top: float, height: float, sides: int, color: Color, kind: float = PLAIN, smooth: bool = false, caps: bool = true) -> void:
	var c := tone(color, kind)
	var slope := (bottom - top) / maxf(height, 0.001)
	for k in sides:
		var a0 := TAU * k / sides
		var a1 := TAU * (k + 1) / sides
		var d0 := Vector3(cos(a0), 0, sin(a0))
		var d1 := Vector3(cos(a1), 0, sin(a1))
		var b0 := xform * (d0 * bottom)
		var b1 := xform * (d1 * bottom)
		var t0 := xform * (d0 * top + Vector3.UP * height)
		var t1 := xform * (d1 * top + Vector3.UP * height)
		if smooth:
			var n0 := (xform.basis * (d0 + Vector3.UP * slope)).normalized()
			var n1 := (xform.basis * (d1 + Vector3.UP * slope)).normalized()
			# Godot toma como cara frontal la que va en sentido horario vista de frente.
			_vert(b0, n0, c)
			_vert(b1, n1, c)
			_vert(t1, n1, c)
			if top > 0.0:
				_vert(b0, n0, c)
				_vert(t1, n1, c)
				_vert(t0, n0, c)
		else:
			var mid := (d0 + d1).normalized()
			var n := (xform.basis * (mid + Vector3.UP * slope)).normalized()
			if top > 0.0:
				_quad(b1, b0, t0, t1, n, c)
			else:
				_tri(b0, t1, b1, n, c)
		if caps:
			var up := (xform.basis * Vector3.UP).normalized()
			if top > 0.0:
				_tri(xform * (Vector3.UP * height), t0, t1, up, c)
			_tri(xform.origin, b1, b0, -up, c)


## Prisma triangular (hastial o techo a dos aguas): base de size.x por size.z
## en y=0, cumbrera a lo largo de Z a la altura size.y.
func gable(xform: Transform3D, size: Vector3, color: Color, kind: float = PLAIN) -> void:
	var c := tone(color, kind)
	var hx := size.x * 0.5
	var hz := size.z * 0.5
	var a := [Vector3(-hx, 0, -hz), Vector3(hx, 0, -hz), Vector3(0, size.y, -hz)]
	var b := [Vector3(-hx, 0, hz), Vector3(hx, 0, hz), Vector3(0, size.y, hz)]
	var pa := [xform * (a[0] as Vector3), xform * (a[1] as Vector3), xform * (a[2] as Vector3)]
	var pb := [xform * (b[0] as Vector3), xform * (b[1] as Vector3), xform * (b[2] as Vector3)]
	_tri(pb[0], pb[1], pb[2], (xform.basis * Vector3.BACK).normalized(), c)
	_tri(pa[1], pa[0], pa[2], (xform.basis * Vector3.FORWARD).normalized(), c)
	var left := (xform.basis * Vector3(-size.y, hx, 0)).normalized()
	var right := (xform.basis * Vector3(size.y, hx, 0)).normalized()
	_quad(pa[0], pb[0], pb[2], pa[2], left, c)
	_quad(pb[1], pa[1], pa[2], pb[2], right, c)
	_quad(pa[0], pa[1], pb[1], pb[0], (xform.basis * Vector3.DOWN).normalized(), c)


## Bolita low-poly (flores, pomos, frutas).
func ball(center: Vector3, radius: float, color: Color, kind: float = PLAIN) -> void:
	var c := tone(color, kind)
	var v := [Vector3.UP, Vector3.DOWN, Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]
	var faces := [[0, 4, 3], [0, 3, 5], [0, 5, 2], [0, 2, 4], [1, 3, 4], [1, 5, 3], [1, 2, 5], [1, 4, 2]]
	for f in faces:
		var p0: Vector3 = v[f[0]]
		var p1: Vector3 = v[f[1]]
		var p2: Vector3 = v[f[2]]
		var n := (p0 + p1 + p2).normalized()
		_tri(center + p0 * radius, center + p2 * radius, center + p1 * radius, n, c)


## Cuadrilatero plano; a, b, c, d en sentido antihorario vistos desde afuera.
func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color, kind: float = PLAIN) -> void:
	var n := (c - a).cross(d - b).normalized()
	_quad(a, b, c, d, n, tone(color, kind))


## Anillo de cajitas (salvavidas, aros, rollos de soga). El eje es +Y del xform.
func ring(xform: Transform3D, radius: float, thickness: float, segments: int, color: Color, kind: float = PLAIN, alt_color: Variant = null) -> void:
	for k in segments:
		var a := TAU * (k + 0.5) / segments
		var col: Color = color
		if alt_color != null and int(k * 4.0 / segments) % 2 == 1:
			col = alt_color
		var seg_len := TAU * radius / segments + thickness * 0.3
		var t := xform * Transform3D(Basis(Vector3.UP, -a), Vector3(cos(a) * radius, 0, sin(a) * radius))
		box(t, Vector3(thickness, thickness, seg_len), col, kind)


## Cuadrilatero con UV de 0 a 1 (vidrios, letreros).
func panel(a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color, kind: float = PLAIN) -> void:
	var n := (c - a).cross(d - b).normalized()
	var col := tone(color, kind, false)
	var uvs := [Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)]
	var pts := [a, b, c, d]
	for i in [0, 2, 1, 0, 3, 2]:
		_st.set_uv(uvs[i])
		_vert(pts[i], n, col)


## Arma el mesh con el material dado.
func commit(material: Material) -> ArrayMesh:
	var mesh := _st.commit()
	if mesh.get_surface_count() > 0:
		mesh.surface_set_material(0, material)
	return mesh


## Instancia lista para agregar a la escena.
func instance(material: Material, node_name: String = "Mesh") -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = commit(material)
	return mi


# --- primitivas ---------------------------------------------------------------------

## a, b, c, d en sentido antihorario vistos desde afuera (la normal n).
func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3, col: Color) -> void:
	_tri(a, b, c, n, col)
	_tri(a, c, d, n, col)


## Emite el triangulo con la cara frontal hacia n.
func _tri(a: Vector3, b: Vector3, c: Vector3, n: Vector3, col: Color) -> void:
	if (b - a).cross(c - a).dot(n) > 0.0:
		var t := b
		b = c
		c = t
	_vert(a, n, col)
	_vert(b, n, col)
	_vert(c, n, col)


func _vert(p: Vector3, n: Vector3, col: Color) -> void:
	_st.set_color(col)
	_st.set_normal(n)
	_st.add_vertex(p)
	_count += 1
