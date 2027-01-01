class_name LandmarkBuilder
extends RefCounted
## El detalle de los puntos de referencia: tablas y pilotes del muelle, el
## ferry de la capitana Rosa, el faro, las torres de los miradores, los
## molinos y los barcos encallados. Aca solo se dibuja (MeshKit); las
## colisiones siguen siendo las piezas simples de IslandProps.

const WOOD := Color(0.52, 0.37, 0.24)
const WOOD_DARK := Color(0.36, 0.25, 0.17)
const WOOD_WET := Color(0.28, 0.22, 0.17)
const STONE := Color(0.6, 0.58, 0.54)
const STONE_DARK := Color(0.45, 0.44, 0.42)
const IRON := Color(0.16, 0.16, 0.17)
const ROPE := Color(0.72, 0.62, 0.44)
const WHITE := Color(0.92, 0.9, 0.86)
const RED := Color(0.72, 0.22, 0.2)
const NAVY := Color(0.16, 0.22, 0.32)


# --- muelle -----------------------------------------------------------------------

## Tablas, largueros, pilotes con cruces, barandas de soga, bolardos y carga.
## Devuelve los puntos de los faroles (para la luz).
static func dock(kit: MeshKit, deck_y: float, start_z: float, length: float, rng: RandomNumberGenerator) -> Array[Vector3]:
	var width := 4.0
	var top := deck_y + 0.15
	# Tablas de lado a lado, cada una con su tono y alguna un poco torcida.
	var z := start_z
	while z < start_z + length:
		var w := 0.28
		var c := WOOD.darkened(rng.randf() * 0.18).lightened(rng.randf() * 0.05)
		var yaw := rng.randf_range(-0.012, 0.012)
		kit.box(Transform3D(Basis(Vector3.UP, yaw), Vector3(rng.randf_range(-0.03, 0.03), top - 0.04, z + w * 0.5)), Vector3(width + rng.randf_range(-0.06, 0.1), 0.08, w - 0.025), c, MeshKit.WOOD)
		z += w
	# Largueros bajo las tablas.
	for x: float in [-1.7, 0.0, 1.7]:
		kit.block(Vector3(x, top - 0.2, start_z + length * 0.5), Vector3(0.22, 0.24, length), WOOD_DARK, MeshKit.WOOD)
	# Pilotes (suben sobre la tabla en los bordes) y cruces de San Andres.
	z = start_z + 4.0
	var posts: Array[float] = []
	while z < start_z + length:
		posts.append(z)
		for x: float in [-1.95, 1.95]:
			kit.cylinder(Transform3D(Basis(), Vector3(x, -3.6, z)), 0.2, 0.18, top + 3.6 + 0.55, 7, WOOD_WET, MeshKit.WOOD, true)
			kit.cylinder(Transform3D(Basis(), Vector3(x, top + 0.55, z)), 0.18, 0.12, 0.08, 7, WOOD_WET, MeshKit.WOOD)
		for s: float in [-1.0, 1.0]:
			kit.box(Transform3D(Basis(Vector3.BACK, s * 0.62), Vector3(0, top - 1.35, z)), Vector3(0.12, 4.4, 0.12), WOOD_WET, MeshKit.WOOD)
		kit.block(Vector3(0, top - 0.42, z), Vector3(4.1, 0.18, 0.16), WOOD_WET, MeshKit.WOOD)
		z += 6.0
	# Baranda de soga en el primer tramo, colgando entre pilotes.
	for i in range(0, mini(4, posts.size() - 1)):
		for x: float in [-1.95, 1.95]:
			_sag_rope(kit, Vector3(x, top + 0.5, posts[i]), Vector3(x, top + 0.5, posts[i + 1]), 0.18)
	# Bolardos al final, con sogas hacia el ferry.
	var end := start_z + length
	for bz in [end - 14.0, end - 4.0]:
		_bollard(kit, Vector3(1.6, top, bz))
		_sag_rope(kit, Vector3(1.6, top + 0.35, bz), Vector3(4.4, top + 0.6, bz + (1.5 if bz > end - 10.0 else -1.5)), 0.35)
	# Carga: cajas, barriles, redes, una nasa y un rollo de soga.
	_crate(kit, Vector3(-1.3, top, start_z + 14.0), 0.2, 0.7, rng)
	_crate(kit, Vector3(-1.35, top + 0.7, start_z + 14.05), -0.1, 0.55, rng)
	_crate(kit, Vector3(-0.6, top, start_z + 14.3), 0.6, 0.6, rng)
	_barrel(kit, Vector3(-1.35, top, start_z + 28.0), rng)
	_barrel(kit, Vector3(-0.75, top, start_z + 28.4), rng)
	_net(kit, Vector3(-1.2, top, start_z + 36.0), rng)
	_trap(kit, Vector3(1.2, top, start_z + 21.0), 0.4)
	_trap(kit, Vector3(1.35, top + 0.45, start_z + 21.1), -0.3)
	_coil(kit, Vector3(-1.2, top, end - 6.0))
	# Faroles en postes en la punta del muelle.
	var lamps: Array[Vector3] = []
	for x: float in [-1.7, 1.7]:
		var base := Vector3(x, top, end - 0.5)
		kit.cylinder(Transform3D(Basis(), base), 0.09, 0.07, 2.6, 6, WOOD_DARK, MeshKit.WOOD)
		kit.block(base + Vector3(-signf(x) * 0.22, 2.55, 0), Vector3(0.5, 0.05, 0.05), IRON, MeshKit.METAL)
		var p := base + Vector3(-signf(x) * 0.42, 2.25, 0)
		_lantern_cage(kit, p)
		lamps.append(p)
	# Bote de remos amarrado al costado.
	_rowboat(kit, Transform3D(Basis(Vector3.UP, 0.08), Vector3(-3.9, 0.15, start_z + 33.0)))
	_sag_rope(kit, Vector3(-1.95, top + 0.5, posts[min(5, posts.size() - 1)]), Vector3(-3.8, 0.6, start_z + 34.6), 0.6)
	return lamps


static func _sag_rope(kit: MeshKit, a: Vector3, b: Vector3, sag: float) -> void:
	var steps := 6
	var prev := a
	for k in range(1, steps + 1):
		var t := float(k) / steps
		var p := a.lerp(b, t) + Vector3.DOWN * sag * 4.0 * t * (1.0 - t)
		_segment(kit, prev, p, 0.035, ROPE, MeshKit.CLOTH)
		prev = p


## Caja delgada de un punto a otro (soga, varilla).
static func _segment(kit: MeshKit, a: Vector3, b: Vector3, thick: float, color: Color, kind: float) -> void:
	var d := b - a
	var span := d.length()
	if span < 0.001:
		return
	var z := d / span
	var x := Vector3.UP.cross(z)
	if x.length() < 0.01:
		x = Vector3.RIGHT
	x = x.normalized()
	var y := z.cross(x)
	kit.box(Transform3D(Basis(x, y, z), (a + b) * 0.5), Vector3(thick, thick, span), color, kind)


static func _bollard(kit: MeshKit, p: Vector3) -> void:
	kit.cylinder(Transform3D(Basis(), p), 0.16, 0.13, 0.36, 8, IRON, MeshKit.METAL, true)
	kit.cylinder(Transform3D(Basis(), p + Vector3(0, 0.36, 0)), 0.21, 0.21, 0.08, 8, IRON, MeshKit.METAL, true)
	kit.ring(Transform3D(Basis(), p + Vector3(0, 0.25, 0)), 0.17, 0.05, 10, ROPE, MeshKit.CLOTH)


static func _crate(kit: MeshKit, p: Vector3, yaw: float, size: float, rng: RandomNumberGenerator) -> void:
	var xf := Transform3D(Basis(Vector3.UP, yaw), p + Vector3(0, size * 0.5, 0))
	var c := Color(0.62, 0.48, 0.3).darkened(rng.randf() * 0.15)
	var h := size * 0.5
	kit.box(xf, Vector3.ONE * (size - 0.04), c, MeshKit.WOOD)
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			kit.box(xf.translated_local(Vector3(sx * (h - 0.03), 0, sz * (h - 0.03))), Vector3(0.07, size, 0.07), c.darkened(0.25), MeshKit.WOOD)
		for sy: float in [-1.0, 1.0]:
			kit.box(xf.translated_local(Vector3(sx * (h - 0.03), sy * (h - 0.03), 0)), Vector3(0.07, 0.07, size), c.darkened(0.25), MeshKit.WOOD)
			kit.box(xf.translated_local(Vector3(0, sy * (h - 0.03), sx * (h - 0.03))), Vector3(size, 0.07, 0.07), c.darkened(0.25), MeshKit.WOOD)


static func _barrel(kit: MeshKit, p: Vector3, rng: RandomNumberGenerator) -> void:
	var xf := Transform3D(Basis(Vector3.UP, rng.randf() * TAU), p)
	var wood := Color(0.5, 0.34, 0.2).darkened(rng.randf() * 0.15)
	kit.cylinder(xf, 0.3, 0.34, 0.42, 10, wood, MeshKit.WOOD, true, false)
	kit.cylinder(xf.translated_local(Vector3(0, 0.42, 0)), 0.34, 0.3, 0.42, 10, wood, MeshKit.WOOD, true, true)
	kit.cylinder(xf, 0.3, 0.3, 0.01, 10, wood, MeshKit.WOOD)
	for y: float in [0.1, 0.4, 0.74]:
		var r := 0.32 + (0.03 if y == 0.4 else 0.005)
		kit.cylinder(xf.translated_local(Vector3(0, y, 0)), r, r, 0.045, 10, IRON, MeshKit.METAL, true, false)


## Red de pesca amontonada con sus boyas.
static func _net(kit: MeshKit, p: Vector3, rng: RandomNumberGenerator) -> void:
	var green := Color(0.28, 0.36, 0.3)
	for k in 7:
		var off := Vector3(rng.randf_range(-0.5, 0.5), 0.0, rng.randf_range(-0.6, 0.6))
		kit.ball(p + off + Vector3(0, 0.12 + rng.randf() * 0.08, 0), rng.randf_range(0.25, 0.38), green.darkened(rng.randf() * 0.2), MeshKit.CLOTH)
	for k in 4:
		var off := Vector3(rng.randf_range(-0.6, 0.6), 0.3, rng.randf_range(-0.6, 0.6))
		kit.ball(p + off, 0.09, Color(0.9, 0.5, 0.18), MeshKit.PLAIN)


## Nasa de madera para langostas.
static func _trap(kit: MeshKit, p: Vector3, yaw: float) -> void:
	var xf := Transform3D(Basis(Vector3.UP, yaw), p + Vector3(0, 0.22, 0))
	for sx: float in [-1.0, 1.0]:
		for sy: float in [-1.0, 1.0]:
			kit.box(xf.translated_local(Vector3(sx * 0.33, sy * 0.2, 0)), Vector3(0.05, 0.05, 0.9), WOOD, MeshKit.WOOD)
	for k in 5:
		var zz := -0.42 + k * 0.21
		kit.box(xf.translated_local(Vector3(0, 0.2, zz)), Vector3(0.7, 0.03, 0.03), WOOD, MeshKit.WOOD)
		kit.box(xf.translated_local(Vector3(0.33, 0, zz)), Vector3(0.03, 0.4, 0.03), WOOD, MeshKit.WOOD)
		kit.box(xf.translated_local(Vector3(-0.33, 0, zz)), Vector3(0.03, 0.4, 0.03), WOOD, MeshKit.WOOD)
	kit.box(xf.translated_local(Vector3(0, -0.2, 0)), Vector3(0.7, 0.03, 0.9), WOOD_DARK, MeshKit.WOOD)


static func _coil(kit: MeshKit, p: Vector3) -> void:
	for k in 4:
		kit.ring(Transform3D(Basis(), p + Vector3(0, 0.04 + k * 0.07, 0)), 0.3 - k * 0.02, 0.07, 12, ROPE, MeshKit.CLOTH)


static func _lantern_cage(kit: MeshKit, p: Vector3) -> void:
	kit.cylinder(Transform3D(Basis(), p + Vector3(0, -0.17, 0)), 0.11, 0.13, 0.03, 6, IRON, MeshKit.METAL)
	for k in 6:
		var a := TAU * k / 6.0
		kit.block(p + Vector3(cos(a) * 0.12, 0.0, sin(a) * 0.12), Vector3(0.02, 0.32, 0.02), IRON, MeshKit.METAL)
	kit.cylinder(Transform3D(Basis(), p + Vector3(0, 0.16, 0)), 0.16, 0.02, 0.15, 6, IRON, MeshKit.METAL)
	kit.block(p + Vector3(0, 0.33, 0), Vector3(0.04, 0.06, 0.04), IRON, MeshKit.METAL)


static func _rowboat(kit: MeshKit, xf: Transform3D) -> void:
	var stations := [[-1.7, 0.05, 0.35], [-1.2, 0.5, 0.15], [0.0, 0.72, 0.0], [1.1, 0.6, 0.08], [1.7, 0.08, 0.3]]
	hull(kit, xf, stations, 0.55, Color(0.45, 0.6, 0.62), Color(0.88, 0.85, 0.76), WOOD_DARK)
	for zz: float in [-0.5, 0.5]:
		kit.box(xf.translated_local(Vector3(0, 0.3, zz)), Vector3(1.2, 0.05, 0.25), WOOD, MeshKit.WOOD)
	for s: float in [-1.0, 1.0]:
		kit.box(xf * Transform3D(Basis(Vector3.UP, s * 0.2), Vector3(s * 0.35, 0.36, 0.2)), Vector3(0.06, 0.04, 2.2), WOOD, MeshKit.WOOD)


## Casco por secciones: cada estacion es [z, media manga, altura del fondo].
## top es la altura de la borda; up el color de arriba y low el de la obra viva.
static func hull(kit: MeshKit, xf: Transform3D, stations: Array, top: float, low: Color, up: Color, rail: Color, stripe: float = -1.0, stripe_color: Color = Color.WHITE) -> void:
	for i in stations.size() - 1:
		var a: Array = stations[i]
		var b: Array = stations[i + 1]
		var za: float = a[0]
		var zb: float = b[0]
		var wa: float = a[1]
		var wb: float = b[1]
		var ba: float = a[2]
		var bb: float = b[2]
		var mid_a := (ba + top) * 0.5
		var mid_b := (bb + top) * 0.5
		for s: float in [-1.0, 1.0]:
			# Costado: mitad de arriba recta, mitad de abajo hacia la quilla.
			var p0 := xf * Vector3(s * wa, top, za)
			var p1 := xf * Vector3(s * wb, top, zb)
			var q0 := xf * Vector3(s * wa * 0.97, mid_a, za)
			var q1 := xf * Vector3(s * wb * 0.97, mid_b, zb)
			var k0 := xf * Vector3(s * wa * 0.35, ba, za)
			var k1 := xf * Vector3(s * wb * 0.35, bb, zb)
			if s > 0:
				kit.quad(q1, q0, p0, p1, up, MeshKit.WOOD)
				kit.quad(k1, k0, q0, q1, low, MeshKit.WOOD)
			else:
				kit.quad(q0, q1, p1, p0, up, MeshKit.WOOD)
				kit.quad(k0, k1, q1, q0, low, MeshKit.WOOD)
			# Borda.
			_segment(kit, xf * Vector3(s * wa, top + 0.04, za), xf * Vector3(s * wb, top + 0.04, zb), 0.1, rail, MeshKit.WOOD)
			if stripe > 0.0:
				var ya: float = lerpf(mid_a, top, stripe)
				var yb: float = lerpf(mid_b, top, stripe)
				_segment(kit, xf * Vector3(s * wa * 0.99 + s * 0.02, ya, za), xf * Vector3(s * wb * 0.99 + s * 0.02, yb, zb), 0.16, stripe_color, MeshKit.PLAIN)
		# Fondo.
		kit.quad(xf * Vector3(wa * 0.35, ba, za), xf * Vector3(wb * 0.35, bb, zb), xf * Vector3(-wb * 0.35, bb, zb), xf * Vector3(-wa * 0.35, ba, za), low, MeshKit.WOOD)
		# Cubierta (un poco bajo la borda).
		kit.quad(xf * Vector3(-wa * 0.95, top - 0.12, za), xf * Vector3(-wb * 0.95, top - 0.12, zb), xf * Vector3(wb * 0.95, top - 0.12, zb), xf * Vector3(wa * 0.95, top - 0.12, za), WOOD, MeshKit.WOOD)


# --- el ferry ---------------------------------------------------------------------

## Ferry: casco con franja, cabina con ventanas, chimenea, mastil con bandera,
## barandas y salvavidas. Devuelve el punto de la boca de la chimenea.
static func ferry(kit: MeshKit, glass: MeshKit, rng: RandomNumberGenerator) -> Vector3:
	var xf := Transform3D()
	var stations := [[-8.0, 2.4, 0.6], [-6.5, 2.95, 0.15], [-2.0, 3.05, 0.0], [3.0, 3.0, 0.0], [6.0, 2.4, 0.25], [8.0, 0.4, 1.0]]
	hull(kit, xf, stations, 2.3, Color(0.2, 0.22, 0.26), WHITE, WOOD_DARK, 0.15, RED)
	# Popa plana.
	kit.quad(Vector3(-2.4, 2.3, -8.0), Vector3(2.4, 2.3, -8.0), Vector3(0.84, 0.6, -8.0), Vector3(-0.84, 0.6, -8.0), WHITE, MeshKit.WOOD)
	# Barandas alrededor de la cubierta.
	for i in stations.size() - 1:
		var a: Array = stations[i]
		var b: Array = stations[i + 1]
		for s: float in [-1.0, 1.0]:
			var pa := Vector3(s * (a[1] - 0.12), 2.3, a[0])
			var pb := Vector3(s * (b[1] - 0.12), 2.3, b[0])
			_segment(kit, pa + Vector3.UP * 0.9, pb + Vector3.UP * 0.9, 0.06, WHITE, MeshKit.METAL)
			_segment(kit, pa + Vector3.UP * 0.45, pb + Vector3.UP * 0.45, 0.04, WHITE, MeshKit.METAL)
			var n := int(pa.distance_to(pb) / 0.9) + 1
			for k in n:
				var p := pa.lerp(pb, float(k) / n)
				kit.block(p + Vector3.UP * 0.45, Vector3(0.05, 0.9, 0.05), WHITE, MeshKit.METAL)
	# Cabina con ventanas, puerta y techo con baranda.
	var cab := Vector3(0, 2.3, 1.5)
	var cw := 3.6
	var ch := 2.3
	var cd := 5.0
	kit.block(cab + Vector3(0, ch * 0.5, 0), Vector3(cw, ch, cd), WHITE, MeshKit.PLASTER)
	kit.block(cab + Vector3(0, 0.15, 0), Vector3(cw + 0.06, 0.3, cd + 0.06), NAVY, MeshKit.PLAIN)
	kit.block(cab + Vector3(0, ch + 0.08, 0), Vector3(cw + 0.5, 0.16, cd + 0.6), RED, MeshKit.PLAIN)
	for s: float in [-1.0, 1.0]:
		for k in 3:
			var zz := cab.z - 1.6 + k * 1.6
			var x := s * (cw * 0.5 + 0.01)
			var y0 := cab.y + 1.1
			var y1 := cab.y + 1.9
			if s > 0:
				glass.panel(Vector3(x, y0, zz + 0.5), Vector3(x, y0, zz - 0.5), Vector3(x, y1, zz - 0.5), Vector3(x, y1, zz + 0.5), Color.WHITE)
			else:
				glass.panel(Vector3(x, y0, zz - 0.5), Vector3(x, y0, zz + 0.5), Vector3(x, y1, zz + 0.5), Vector3(x, y1, zz - 0.5), Color.WHITE)
			for e: float in [-1.0, 1.0]:
				kit.block(Vector3(x + s * 0.02, (y0 + y1) * 0.5, zz + e * 0.53), Vector3(0.05, 0.9, 0.06), NAVY, MeshKit.PLAIN)
				kit.block(Vector3(x + s * 0.02, (y0 + y1) * 0.5 + e * 0.43, zz), Vector3(0.05, 0.06, 1.12), NAVY, MeshKit.PLAIN)
	# Ventanas del puente, al frente.
	var fz := cab.z + cd * 0.5 + 0.01
	for k in 3:
		var xx := -1.1 + k * 1.1
		glass.panel(Vector3(xx - 0.45, cab.y + 1.1, fz), Vector3(xx + 0.45, cab.y + 1.1, fz), Vector3(xx + 0.45, cab.y + 1.95, fz), Vector3(xx - 0.45, cab.y + 1.95, fz), Color.WHITE)
		kit.block(Vector3(xx, cab.y + 1.52, fz - 0.02), Vector3(1.0, 0.95, 0.04), NAVY, MeshKit.PLAIN)
	# Puerta atras y salvavidas en los costados.
	kit.block(Vector3(0, cab.y + 1.0, cab.z - cd * 0.5 - 0.02), Vector3(0.9, 2.0, 0.06), NAVY, MeshKit.PLAIN)
	for s: float in [-1.0, 1.0]:
		var ring_xf := Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(s * (cw * 0.5 + 0.06), cab.y + 0.7, cab.z + 1.6))
		kit.ring(ring_xf, 0.28, 0.1, 16, RED, MeshKit.CLOTH, WHITE)
	for s: float in [-1.0, 1.0]:
		for k in 5:
			var zz := cab.z - 2.2 + k * 1.1
			kit.block(Vector3(s * (cw * 0.5 + 0.2), cab.y + ch + 0.6, zz), Vector3(0.04, 0.6, 0.04), WHITE, MeshKit.METAL)
		kit.block(Vector3(s * (cw * 0.5 + 0.2), cab.y + ch + 0.9, cab.z), Vector3(0.06, 0.06, cd + 0.4), WHITE, MeshKit.METAL)
	# Chimenea roja con anillo negro.
	var funnel := Vector3(0, cab.y + ch + 0.16, cab.z - 1.2)
	kit.cylinder(Transform3D(Basis(), funnel), 0.5, 0.45, 1.6, 12, RED, MeshKit.METAL, true)
	kit.cylinder(Transform3D(Basis(), funnel + Vector3(0, 1.3, 0)), 0.46, 0.46, 0.35, 12, Color(0.08, 0.08, 0.08), MeshKit.METAL, true)
	kit.cylinder(Transform3D(Basis(), funnel + Vector3(0, 0.8, 0)), 0.49, 0.49, 0.16, 12, WHITE, MeshKit.METAL, true, false)
	# Mastil con bandera y luces, y un ancla en la proa.
	var mast := Vector3(0, cab.y + ch + 0.16, cab.z + 1.4)
	kit.cylinder(Transform3D(Basis(), mast), 0.08, 0.05, 3.4, 6, WHITE, MeshKit.METAL)
	kit.block(mast + Vector3(0, 2.4, 0), Vector3(1.4, 0.05, 0.05), WHITE, MeshKit.METAL)
	kit.box(Transform3D(Basis(Vector3.UP, 0.15), mast + Vector3(0.0, 3.1, -0.45)), Vector3(0.02, 0.45, 0.8), Color(0.2, 0.45, 0.65), MeshKit.CLOTH)
	kit.box(Transform3D(Basis(Vector3.UP, 0.15), mast + Vector3(0.0, 3.2, -0.45)), Vector3(0.025, 0.12, 0.8), Color(0.95, 0.85, 0.35), MeshKit.CLOTH)
	var anchor := Vector3(1.55, 1.6, 6.6)
	kit.block(anchor, Vector3(0.06, 0.9, 0.08), IRON, MeshKit.METAL)
	kit.block(anchor + Vector3(0, 0.38, 0), Vector3(0.06, 0.06, 0.4), IRON, MeshKit.METAL)
	kit.box(Transform3D(Basis(Vector3.RIGHT, 0.5), anchor + Vector3(0, -0.4, 0.18)), Vector3(0.06, 0.08, 0.4), IRON, MeshKit.METAL)
	kit.box(Transform3D(Basis(Vector3.RIGHT, -0.5), anchor + Vector3(0, -0.4, -0.18)), Vector3(0.06, 0.08, 0.4), IRON, MeshKit.METAL)
	# Bancos en la cubierta de popa y unas cajas.
	for s: float in [-1.0, 1.0]:
		kit.block(Vector3(s * 1.7, 2.6, -4.5), Vector3(0.45, 0.08, 3.0), WOOD, MeshKit.WOOD)
		kit.block(Vector3(s * 1.7, 2.38, -4.5), Vector3(0.38, 0.4, 0.1), WOOD_DARK, MeshKit.WOOD)
	_crate(kit, Vector3(0.3, 2.2, -6.6), 0.3, 0.6, rng)
	_crate(kit, Vector3(-0.5, 2.2, -6.5), -0.2, 0.55, rng)
	return funnel + Vector3(0, 1.7, 0)


# --- faro ---------------------------------------------------------------------------

## Base de piedra, franjas rojas, puerta con alero, ventanitas en espiral y la
## linterna con su reja de vidrios, techo, bola y veleta. door_dir es hacia
## donde mira la puerta (en el plano XZ, local al faro).
static func lighthouse(kit: MeshKit, glass: MeshKit, door_dir: Vector3) -> void:
	kit.cylinder(Transform3D(Basis(), Vector3(0, -1.6, 0)), 4.1, 3.8, 1.9, 14, STONE, MeshKit.MASONRY)
	kit.cylinder(Transform3D(Basis(), Vector3(0, 0.27, 0)), 3.9, 3.9, 0.1, 14, STONE_DARK, MeshKit.MASONRY)
	for band in [[5.0, 6.2], [8.4, 9.6]]:
		var y0: float = band[0]
		var y1: float = band[1]
		kit.cylinder(Transform3D(Basis(), Vector3(0, y0, 0)), _tower_r(y0) + 0.1, _tower_r(y1) + 0.1, y1 - y0, 20, RED, MeshKit.PLAIN, true, false)
	var yaw := atan2(door_dir.x, door_dir.z)
	var face := func(y: float, angle: float) -> Transform3D:
		var r := _tower_r(y)
		var b := Basis(Vector3.UP, yaw + angle)
		return Transform3D(b, b * Vector3(0, y, r))
	# Puerta.
	var d: Transform3D = face.call(0.37, 0.0)
	d = d.translated_local(Vector3(0, -0.37, 0))
	kit.box(d.translated_local(Vector3(0, 1.5, 0.02)), Vector3(1.2, 2.3, 0.14), Color(0.2, 0.32, 0.4), MeshKit.WOOD)
	for s: float in [-1.0, 1.0]:
		kit.box(d.translated_local(Vector3(s * 0.7, 1.55, 0.05)), Vector3(0.22, 2.5, 0.22), STONE_DARK, MeshKit.MASONRY)
	kit.box(d.translated_local(Vector3(0, 2.85, 0.06)), Vector3(1.7, 0.25, 0.26), STONE_DARK, MeshKit.MASONRY)
	kit.box(d * Transform3D(Basis(Vector3.RIGHT, 0.3), Vector3(0, 3.2, 0.45)), Vector3(1.8, 0.08, 0.9), RED, MeshKit.TILE)
	kit.ball(d * Vector3(0.35, 1.45, 0.12), 0.05, Color(0.7, 0.58, 0.3), MeshKit.METAL)
	kit.box(d.translated_local(Vector3(0, 0.3, 0.75)), Vector3(1.6, 0.14, 0.9), STONE_DARK, MeshKit.MASONRY)
	# Ventanitas en espiral (la escalera de adentro).
	var spiral := [[3.3, 0.9], [7.3, 2.6], [10.7, 4.3], [12.6, 0.2]]
	for w in spiral:
		var f: Transform3D = face.call(w[0], w[1])
		kit.box(f.translated_local(Vector3(0, 0, 0.0)), Vector3(0.7, 1.0, 0.18), STONE_DARK, MeshKit.MASONRY)
		kit.box(f.translated_local(Vector3(0, -0.56, 0.08)), Vector3(0.8, 0.1, 0.25), STONE_DARK, MeshKit.MASONRY)
		glass.panel(f * Vector3(-0.25, -0.38, 0.1), f * Vector3(0.25, -0.38, 0.1), f * Vector3(0.25, 0.38, 0.1), f * Vector3(-0.25, 0.38, 0.1), Color.WHITE)
	# Linterna: base, vidrios con reja, techo, bola y veleta.
	kit.cylinder(Transform3D(Basis(), Vector3(0, 15.9, 0)), 1.75, 1.75, 0.2, 12, IRON, MeshKit.METAL)
	for k in 8:
		var a := TAU * k / 8.0
		kit.block(Vector3(cos(a) * 1.62, 17.1, sin(a) * 1.62), Vector3(0.08, 2.3, 0.08), IRON, MeshKit.METAL)
	for y: float in [16.2, 17.1, 18.2]:
		kit.ring(Transform3D(Basis(), Vector3(0, y, 0)), 1.63, 0.06, 16, IRON, MeshKit.METAL)
	kit.cylinder(Transform3D(Basis(), Vector3(0, 18.2, 0)), 2.5, 2.5, 0.12, 12, RED.darkened(0.2), MeshKit.METAL)
	kit.cylinder(Transform3D(Basis(), Vector3(0, 20.2, 0)), 0.16, 0.08, 0.6, 6, IRON, MeshKit.METAL)
	kit.ball(Vector3(0, 20.9, 0), 0.22, IRON, MeshKit.METAL)
	kit.block(Vector3(0, 21.5, 0), Vector3(0.04, 1.0, 0.04), IRON, MeshKit.METAL)
	kit.box(Transform3D(Basis(Vector3.UP, 0.6), Vector3(0, 21.7, 0)), Vector3(0.03, 0.2, 0.7), IRON, MeshKit.METAL)
	kit.block(Vector3(0, 21.35, 0), Vector3(0.5, 0.03, 0.03), IRON, MeshKit.METAL)
	kit.block(Vector3(0, 21.35, 0), Vector3(0.03, 0.03, 0.5), IRON, MeshKit.METAL)


## Radio del fuste del faro a la altura y (de 3.2 abajo a 2.2 a los 16 m).
static func _tower_r(y: float) -> float:
	return lerpf(3.2, 2.2, clampf(y / 16.0, 0.0, 1.0))


# --- miradores, molinos y barcos --------------------------------------------------

## Torre de piedra del mirador: hiladas, troneras, almenas y brasero.
static func lookout(kit: MeshKit) -> void:
	for y: float in [1.5, 6.0, 10.5]:
		var r := lerpf(2.1, 1.7, (y - 1.0) / 14.0) + 0.05
		kit.cylinder(Transform3D(Basis(), Vector3(0, y, 0)), r, r, 0.3, 8, STONE_DARK, MeshKit.MASONRY)
	for k in 4:
		var a := TAU * k / 4.0 + PI * 0.25
		for y: float in [4.0, 8.5, 12.5]:
			var r := lerpf(2.1, 1.7, (y - 1.0) / 14.0)
			var b := Basis(Vector3.UP, a)
			kit.box(Transform3D(b, b * Vector3(0, y, r)), Vector3(0.22, 0.9, 0.1), Color(0.08, 0.08, 0.09))
			kit.box(Transform3D(b, b * Vector3(0, y + 0.52, r + 0.02)), Vector3(0.45, 0.14, 0.14), STONE_DARK, MeshKit.MASONRY)
	# Almenas sobre el borde del mirador.
	for k in 8:
		var a := TAU * (k + 0.5) / 8.0
		var b := Basis(Vector3.UP, a)
		kit.box(Transform3D(b, b * Vector3(0, 16.0, 2.75)), Vector3(0.9, 0.8, 0.45), STONE, MeshKit.MASONRY)
	# Brasero de hierro sobre un pedestal, con lena.
	kit.cylinder(Transform3D(Basis(), Vector3(0, 16.5, 0)), 0.95, 0.95, 0.12, 10, IRON, MeshKit.METAL)
	for k in 6:
		var a := TAU * k / 6.0
		kit.block(Vector3(cos(a) * 0.82, 16.75, sin(a) * 0.82), Vector3(0.06, 0.45, 0.06), IRON, MeshKit.METAL)
	kit.ring(Transform3D(Basis(), Vector3(0, 16.95, 0)), 0.85, 0.07, 14, IRON, MeshKit.METAL)
	for k in 5:
		var a := TAU * k / 5.0
		var b := Basis(Vector3.UP, a) * Basis(Vector3.RIGHT, 0.9)
		kit.cylinder(Transform3D(b, Vector3(cos(a) * 0.25, 16.6, sin(a) * 0.25)), 0.07, 0.07, 0.7, 5, Color(0.36, 0.25, 0.16), MeshKit.WOOD)


## Molino: zocalo, puerta, ventanitas y la cupula con su eje.
static func windmill(kit: MeshKit, glass: MeshKit) -> void:
	kit.cylinder(Transform3D(Basis(), Vector3(0, -0.4, 0)), 2.85, 2.7, 1.2, 10, STONE, MeshKit.MASONRY)
	var door := Basis(Vector3.UP, PI * 0.5)
	kit.box(Transform3D(door, door * Vector3(0, 1.05, 2.42)), Vector3(1.0, 2.0, 0.14), Color(0.42, 0.3, 0.2), MeshKit.WOOD)
	kit.box(Transform3D(door, door * Vector3(0, 2.15, 2.44)), Vector3(1.3, 0.16, 0.2), WOOD_DARK, MeshKit.WOOD)
	for w in [[3.6, PI * 0.5], [5.6, -0.6], [7.2, PI * 1.2]]:
		var y: float = w[0]
		var b := Basis(Vector3.UP, w[1])
		var r := lerpf(2.6, 1.7, y / 9.0)
		var f := Transform3D(b, b * Vector3(0, y, r))
		kit.box(f, Vector3(0.62, 0.78, 0.12), WOOD_DARK, MeshKit.WOOD)
		glass.panel(f * Vector3(-0.22, -0.3, 0.07), f * Vector3(0.22, -0.3, 0.07), f * Vector3(0.22, 0.3, 0.07), f * Vector3(-0.22, 0.3, 0.07), Color.WHITE)
	kit.ring(Transform3D(Basis(), Vector3(0, 9.0, 0)), 1.85, 0.16, 14, WOOD_DARK, MeshKit.WOOD)
	kit.box(Transform3D(Basis(), Vector3(0, 8.4, -1.6)), Vector3(0.3, 0.3, 1.4), WOOD_DARK, MeshKit.WOOD)


## Aspas del molino (local al nodo que gira): varas, listones y velas de tela.
static func windmill_blades(kit: MeshKit) -> void:
	kit.cylinder(Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0, 0, -0.05)), 0.28, 0.28, 0.4, 8, WOOD_DARK, MeshKit.WOOD)
	for k in 4:
		var b := Basis(Vector3.BACK, TAU * k / 4.0)
		var arm := Transform3D(b, Vector3.ZERO)
		kit.box(arm.translated_local(Vector3(0, 3.4, 0)), Vector3(0.18, 6.8, 0.14), WOOD_DARK, MeshKit.WOOD)
		for r in 9:
			var y := 1.2 + r * 0.66
			kit.box(arm.translated_local(Vector3(0.42, y, 0.0)), Vector3(0.84, 0.05, 0.05), WOOD, MeshKit.WOOD)
		kit.box(arm.translated_local(Vector3(0.84, 4.0, 0.0)), Vector3(0.05, 5.6, 0.05), WOOD, MeshKit.WOOD)
		kit.box(arm.translated_local(Vector3(0.42, 4.0, 0.05)), Vector3(0.78, 5.5, 0.02), Color(0.9, 0.86, 0.76), MeshKit.CLOTH)


## Costillar y tablas rotas del barco encallado (local al casco inclinado).
static func wreck(kit: MeshKit, rng: RandomNumberGenerator) -> void:
	for k in 7:
		var z := -5.4 + k * 1.8
		for s: float in [-1.0, 1.0]:
			var tilt := Basis(Vector3.BACK, s * 0.25)
			kit.box(Transform3D(tilt, Vector3(s * 2.15, 1.7 + rng.randf() * 0.6, z)), Vector3(0.18, 2.2 + rng.randf(), 0.2), WOOD_WET, MeshKit.WOOD)
	for k in 6:
		var y := 0.3 + k * 0.32
		var span := rng.randf_range(4.0, 10.0)
		kit.block(Vector3(2.28, y, rng.randf_range(-3.0, 3.0)), Vector3(0.08, 0.26, span), WOOD_WET.lightened(rng.randf() * 0.1), MeshKit.WOOD)
	for k in 4:
		kit.box(Transform3D(Basis(Vector3.UP, rng.randf_range(-0.6, 0.6)), Vector3(rng.randf_range(-1.5, 1.5), 1.95, rng.randf_range(-4.5, 4.5))), Vector3(rng.randf_range(0.3, 0.6), 0.08, rng.randf_range(1.0, 2.2)), WOOD_WET, MeshKit.WOOD)
	for k in 3:
		_segment(kit, Vector3(0, 5.5, 1.5), Vector3(rng.randf_range(-2.0, 2.0), 1.9, rng.randf_range(-5.0, 5.0)), 0.04, ROPE.darkened(0.3), MeshKit.CLOTH)
