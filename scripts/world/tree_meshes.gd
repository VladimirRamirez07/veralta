class_name TreeMeshes
extends RefCounted
## Mallas low-poly de la vegetacion de Veralta: pinos de varios pisos con
## faldas caidas, arboles de copa redonda hechos de varios grumos de hojas y
## arbustos. Cada pieza tiene variantes con forma propia. Los colores van por
## cara: las caras de abajo y las del interior de la copa salen mas oscuras
## (una oclusion horneada), y las de arriba reciben un poco mas de luz.
## Los colores estan en sRGB; el shader de follaje los pasa a lineal.

const PINE_VARIANTS: int = 3
const BROADLEAF_VARIANTS: int = 3
const BUSH_VARIANTS: int = 2

const TRUNK := Color(0.4, 0.27, 0.18)
const TRUNK_DARK := Color(0.3, 0.2, 0.14)
const PINE_LOW := Color(0.11, 0.29, 0.21)
const PINE_HIGH := Color(0.26, 0.48, 0.29)
const LEAVES: Array[Color] = [
	Color(0.33, 0.55, 0.24), Color(0.4, 0.62, 0.27), Color(0.28, 0.5, 0.25), Color(0.47, 0.64, 0.28),
]
const BUSH_LEAVES: Array[Color] = [Color(0.3, 0.5, 0.22), Color(0.38, 0.56, 0.24)]


## Pino. variant 0: alto y fino; 1: mediano; 2: ancho y bajo.
static func pine(variant: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1000 + variant
	var shape: Array = [[5, 1.75, 1.15, 2.2], [4, 2.15, 1.25, 1.6], [4, 2.6, 1.0, 1.3]][variant % PINE_VARIANTS]
	var tiers: int = shape[0]
	var base_radius: float = shape[1]
	var spacing: float = shape[2]
	var trunk_height: float = shape[3]
	var st := _begin()
	_trunk(st, Vector3.ZERO, 0.26, 0.16, trunk_height + 0.6, 6, Vector3.ZERO)
	var y := trunk_height
	for i in tiers:
		var t := float(i) / maxf(tiers - 1, 1)
		var radius := base_radius * lerpf(1.0, 0.38, t) * rng.randf_range(0.92, 1.06)
		var height := spacing * 1.9 * lerpf(1.0, 0.8, t)
		var color := PINE_LOW.lerp(PINE_HIGH, t)
		_skirt(st, Vector3(0.0, y, 0.0), radius, height, 9, rng.randf() * TAU, color, rng)
		y += spacing
	# Punta fina.
	_skirt(st, Vector3(0.0, y - 0.1, 0.0), base_radius * 0.22, spacing * 1.3, 6, rng.randf() * TAU, PINE_HIGH.lightened(0.06), rng)
	return st.commit()


## Arbol de copa redonda. variant 0: copa amplia; 1: alto; 2: torcido y bajo.
static func broadleaf(variant: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 2000 + variant
	var st := _begin()
	var trunk_height: float = [2.4, 3.2, 1.9][variant % BROADLEAF_VARIANTS]
	var lean := Vector3([0.0, 0.1, 0.45][variant % BROADLEAF_VARIANTS], 0.0, 0.12)
	var top := Vector3(lean.x, trunk_height, lean.z)
	_trunk(st, Vector3.ZERO, 0.24, 0.15, trunk_height + 0.3, 7, lean)
	# Ramas que salen hacia los grumos de hojas.
	var lumps: Array = []
	var count := 3 + (variant % 2)
	var crown_radius: float = [1.9, 1.55, 2.1][variant % BROADLEAF_VARIANTS]
	var crown_center := top + Vector3(0.0, crown_radius * 0.75, 0.0)
	lumps.append([crown_center, crown_radius])
	for k in count:
		var a := TAU * k / count + rng.randf_range(-0.3, 0.3)
		var out := Vector3(cos(a), 0.0, sin(a))
		var r := crown_radius * rng.randf_range(0.58, 0.72)
		var c := crown_center + out * crown_radius * rng.randf_range(0.7, 0.85) + Vector3.UP * rng.randf_range(-0.55, 0.35)
		lumps.append([c, r])
		var branch_start := top + Vector3.UP * rng.randf_range(-0.6, -0.1)
		_branch(st, branch_start, c.lerp(branch_start, 0.35), 0.09)
	if variant % BROADLEAF_VARIANTS == 1:
		lumps.append([crown_center + Vector3(0.1, crown_radius * 0.85, -0.1), crown_radius * 0.7])
	for i in lumps.size():
		var color: Color = LEAVES[(i + variant) % LEAVES.size()]
		_lump(st, lumps[i][0], lumps[i][1], color, crown_center, rng)
	return st.commit()


## Arbusto: dos o tres grumos pegados al suelo.
static func bush(variant: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 3000 + variant
	var st := _begin()
	var center := Vector3(0.0, 0.35, 0.0)
	var count := 2 + variant
	for k in count:
		var a := TAU * k / count + rng.randf() * 0.5
		var c := center + Vector3(cos(a), 0.0, sin(a)) * 0.42 * float(k > 0) + Vector3.UP * rng.randf_range(0.0, 0.2)
		var r := rng.randf_range(0.48, 0.7) * (1.15 if k == 0 else 1.0)
		_lump(st, c, r, BUSH_LEAVES[(k + variant) % BUSH_LEAVES.size()], center + Vector3.DOWN * 0.3, rng)
	return st.commit()


# --- piezas ----------------------------------------------------------------

static func _begin() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	return st


## Tronco de cono truncado con una leve inclinacion hacia lean.
static func _trunk(st: SurfaceTool, base: Vector3, r0: float, r1: float, height: float, sides: int, lean: Vector3) -> void:
	var top := base + Vector3.UP * height + lean
	for k in sides:
		var a0 := TAU * k / sides
		var a1 := TAU * (k + 1) / sides
		var d0 := Vector3(cos(a0), 0.0, sin(a0))
		var d1 := Vector3(cos(a1), 0.0, sin(a1))
		var b0 := base + d0 * r0 + Vector3.DOWN * 0.3
		var b1 := base + d1 * r0 + Vector3.DOWN * 0.3
		var t0 := top + d0 * r1
		var t1 := top + d1 * r1
		var shade := TRUNK.lerp(TRUNK_DARK, 0.5 + 0.5 * sin(a0 * 2.0))
		var axis := base.lerp(top, 0.5)
		_tri(st, b0, t1, b1, shade, axis)
		_tri(st, b0, t0, t1, shade, axis)


static func _branch(st: SurfaceTool, from: Vector3, to: Vector3, radius: float) -> void:
	var dir := (to - from).normalized()
	var side := dir.cross(Vector3.UP).normalized()
	if side.length() < 0.1:
		side = Vector3.RIGHT
	var up := side.cross(dir).normalized()
	var ring: Array[Vector3] = []
	for k in 4:
		var a := TAU * k / 4.0
		ring.append(side * cos(a) * radius + up * sin(a) * radius)
	var mid := from.lerp(to, 0.5)
	for k in 4:
		var n := (k + 1) % 4
		_tri(st, from + ring[k], to + ring[n] * 0.5, from + ring[n], TRUNK, mid)
		_tri(st, from + ring[k], to + ring[k] * 0.5, to + ring[n] * 0.5, TRUNK, mid)


## Un piso del pino: una falda conica con el borde dentado y caido, y la cara
## de abajo un poco hundida para que se vea el piso de arriba encima.
static func _skirt(st: SurfaceTool, base: Vector3, radius: float, height: float, sides: int, turn: float, color: Color, rng: RandomNumberGenerator) -> void:
	var apex := base + Vector3.UP * height
	var under := base + Vector3.UP * height * 0.28
	var rim: Array[Vector3] = []
	for k in sides:
		var a := turn + TAU * k / sides
		var jag := 1.0 if k % 2 == 0 else 0.78
		var r := radius * jag * rng.randf_range(0.94, 1.06)
		var droop := -height * (0.12 if k % 2 == 0 else 0.02)
		rim.append(base + Vector3(cos(a) * r, droop, sin(a) * r))
	var inside := base + Vector3.UP * height * 0.4
	for k in sides:
		var a: Vector3 = rim[k]
		var b: Vector3 = rim[(k + 1) % sides]
		_tri(st, a, apex, b, color, inside)
		_tri(st, a, b, under, color.darkened(0.35), inside + Vector3.UP * height)


## Grumo de hojas: icosaedro subdividido con el contorno irregular y la base
## achatada. inside es el centro de toda la copa, para oscurecer lo de adentro.
static func _lump(st: SurfaceTool, center: Vector3, radius: float, color: Color, inside: Vector3, rng: RandomNumberGenerator) -> void:
	var t := (1.0 + sqrt(5.0)) / 2.0
	var v: Array[Vector3] = [
		Vector3(-1, t, 0), Vector3(1, t, 0), Vector3(-1, -t, 0), Vector3(1, -t, 0),
		Vector3(0, -1, t), Vector3(0, 1, t), Vector3(0, -1, -t), Vector3(0, 1, -t),
		Vector3(t, 0, -1), Vector3(t, 0, 1), Vector3(-t, 0, -1), Vector3(-t, 0, 1),
	]
	var faces := [
		[0, 11, 5], [0, 5, 1], [0, 1, 7], [0, 7, 10], [0, 10, 11],
		[1, 5, 9], [5, 11, 4], [11, 10, 2], [10, 7, 6], [7, 1, 8],
		[3, 9, 4], [3, 4, 2], [3, 2, 6], [3, 6, 8], [3, 8, 9],
		[4, 9, 5], [2, 4, 11], [6, 2, 10], [8, 6, 7], [9, 8, 1],
	]
	var phase := rng.randf() * 10.0
	var displaced := {}
	for f in faces:
		var a: Vector3 = v[f[0]].normalized()
		var b: Vector3 = v[f[1]].normalized()
		var c: Vector3 = v[f[2]].normalized()
		var ab := (a + b).normalized()
		var bc := (b + c).normalized()
		var ca := (c + a).normalized()
		for tri in [[a, ab, ca], [ab, b, bc], [ca, bc, c], [ab, bc, ca]]:
			var p: Array[Vector3] = []
			for dir in tri:
				var key := Vector3i(roundi(dir.x * 1000.0), roundi(dir.y * 1000.0), roundi(dir.z * 1000.0))
				if not displaced.has(key):
					var bump := 1.0 + 0.13 * sin(dir.x * 5.1 + phase) * cos(dir.z * 4.3 + phase * 0.7) + 0.07 * sin(dir.y * 7.0 + phase)
					var d: Vector3 = dir * bump
					d.y *= 0.82 if d.y > 0.0 else 0.55
					displaced[key] = center + d * radius
				p.append(displaced[key])
			_tri(st, p[0], p[1], p[2], color, center, inside)


## Triangulo con normal plana hacia afuera de inside. El color se sombrea segun
## hacia donde mira la cara y que tan adentro de la copa queda.
static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, color: Color, inside: Vector3, crown := Vector3.INF) -> void:
	var n := (b - a).cross(c - a).normalized()
	var mid := (a + b + c) / 3.0
	if n.dot(mid - inside) < 0.0:
		var tmp := b
		b = c
		c = tmp
		n = -n
	var light := 0.78 + 0.3 * clampf(n.y * 0.5 + 0.5, 0.0, 1.0)
	if crown != Vector3.INF:
		# Lo que mira hacia el centro de la copa queda en sombra.
		var outward := (mid - crown).normalized()
		light *= lerpf(0.72, 1.05, clampf(outward.dot(n) * 0.5 + 0.5, 0.0, 1.0))
	var shaded := Color(color.r * light, color.g * light, color.b * light)
	st.set_color(shaded)
	for p in [a, c, b]:
		st.set_normal(n)
		st.add_vertex(p)
