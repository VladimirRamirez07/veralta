class_name HouseBuilder
extends RefCounted
## Arma una casa del pueblo con todo su detalle: zocalo de piedra, paredes de
## revoque con entramado de madera, ventanas con marco, parteluz, postigos y
## maceteros, puerta de tablas con farol, alero sobre la puerta, techo de
## tejas con cumbrera, chimenea con humo y cosas apoyadas contra las paredes.
##
## Todo lo opaco queda en un solo mesh (MeshKit); el vidrio de las ventanas
## y el del farol van aparte porque se encienden de noche.
##
## La casa mira hacia +Z (la puerta) y su origen esta en el suelo, en el
## centro. La caja de colision es la misma que antes (size), asi los caminos
## de los vecinos y las puertas de los interiores no cambian.

const STONE := Color(0.6, 0.58, 0.54)
const STONE_DARK := Color(0.46, 0.45, 0.43)
const BEAM := Color(0.34, 0.23, 0.15)
const PLANK := Color(0.5, 0.36, 0.24)
const IRON := Color(0.16, 0.16, 0.17)
const LEAF := Color(0.28, 0.46, 0.24)
const FLOWERS: Array[Color] = [
	Color(0.9, 0.3, 0.32), Color(0.95, 0.78, 0.3), Color(0.92, 0.55, 0.75),
	Color(0.95, 0.94, 0.9), Color(0.55, 0.45, 0.85),
]
## Colores de postigos y puertas.
const TRIMS: Array[Color] = [
	Color(0.2, 0.38, 0.3), Color(0.2, 0.33, 0.5), Color(0.55, 0.22, 0.18),
	Color(0.7, 0.55, 0.22), Color(0.18, 0.44, 0.45), Color(0.42, 0.3, 0.5),
]

const PLINTH: float = 0.5
const DOOR_W: float = 1.2
const DOOR_H: float = 2.2

var kit: MeshKit
var glass: MeshKit
var lamp: MeshKit
var rng := RandomNumberGenerator.new()
var size: Vector3
var trim: Color
var is_inn: bool = false
var timber: bool = false
## Piezas con colision apoyadas contra la casa (barriles, bancos, lena).
var props_shapes: Array = []


## Construye la casa dentro de "house". Devuelve lo que VillageLife necesita
## para encender las ventanas, el farol y el humo.
func build(house: Node3D, house_size: Vector3, wall: Color, roof: Color, index: int, inn: bool) -> Dictionary:
	size = house_size
	is_inn = inn
	rng.seed = 7919 * (index + 3)
	kit = MeshKit.new(index * 31 + 5)
	glass = MeshKit.new(1)
	lamp = MeshKit.new(2)
	trim = TRIMS[index % TRIMS.size()]
	timber = not inn and index % 3 == 1
	var hx := size.x * 0.5
	var hz := size.z * 0.5
	var h := size.y
	# Zocalo de piedra (entra en el suelo para tapar las pendientes), con el
	# hueco de la puerta en el frente.
	var ph := PLINTH + 0.9
	var py := (PLINTH - 0.9) * 0.5
	var t := 0.24
	kit.block(Vector3(0, py, -hz), Vector3(size.x + t, ph, t), STONE, MeshKit.MASONRY)
	for sx: float in [-1.0, 1.0]:
		kit.block(Vector3(sx * hx, py, 0), Vector3(t, ph, size.z), STONE, MeshKit.MASONRY)
	var gap := DOOR_W * 0.5 + 0.16
	var seg := hx - gap + t * 0.5
	for sx: float in [-1.0, 1.0]:
		kit.block(Vector3(sx * (gap + seg * 0.5), py, hz), Vector3(seg, ph, t), STONE, MeshKit.MASONRY)
		kit.block(Vector3(sx * (gap + seg * 0.5), PLINTH + 0.03, hz + 0.02), Vector3(seg, 0.06, t + 0.06), STONE_DARK, MeshKit.MASONRY)
	kit.block(Vector3(0, PLINTH + 0.03, -hz - 0.02), Vector3(size.x + t + 0.06, 0.06, t + 0.06), STONE_DARK, MeshKit.MASONRY)
	for sx: float in [-1.0, 1.0]:
		kit.block(Vector3(sx * (hx + 0.02), PLINTH + 0.03, 0), Vector3(t + 0.06, 0.06, size.z), STONE_DARK, MeshKit.MASONRY)
	# Paredes.
	kit.block(Vector3(0, (PLINTH + h) * 0.5, 0), Vector3(size.x, h - PLINTH, size.z), wall, MeshKit.PLASTER)
	_frame(hx, hz, h)
	_windows(hx, hz)
	_door(hz)
	var roof_info := _roof(hx, hz, h, roof, wall)
	var chimney_top := _chimney(hx, hz, h, roof_info)
	if is_inn:
		_balcony(hz)
		_sign(hx, hz, "inn")
	elif index == 1:
		_sign(hx, hz, "map")
	_clutter(hx, hz)
	# Mallas.
	var body := kit.instance(WorldMaterials.props(), "Body")
	house.add_child(body)
	var glass_mi := glass.instance(WorldMaterials.window(), "Windows")
	glass_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	glass_mi.set_instance_shader_parameter("seed", float(index) * 1.7 + 0.3)
	house.add_child(glass_mi)
	var lamp_mi := lamp.instance(WorldMaterials.lantern_glass(), "LanternGlass")
	lamp_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	house.add_child(lamp_mi)
	var light := OmniLight3D.new()
	light.name = "DoorLight"
	light.position = _lantern_point(hz)
	light.light_color = Color(1.0, 0.74, 0.45)
	light.light_energy = 1.4
	light.omni_range = 7.0
	light.omni_attenuation = 1.3
	light.visible = false
	house.add_child(light)
	var smoke := ChimneySmoke.create()
	smoke.position = chimney_top
	house.add_child(smoke)
	# Colision: la caja de siempre mas las piezas de afuera.
	var solid := StaticBody3D.new()
	solid.name = "Collision"
	house.add_child(solid)
	_shape(solid, Vector3(0, h * 0.5, 0), size)
	for s in props_shapes:
		_shape(solid, s[0], s[1])
	return {"windows": glass_mi, "lantern": lamp_mi, "light": light, "smoke": smoke, "inn": is_inn}


# --- estructura ---------------------------------------------------------------------

## Esquineros, soleras y, en las casas de entramado, pies derechos y tornapuntas.
func _frame(hx: float, hz: float, h: float) -> void:
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			kit.block(Vector3(sx * (hx - 0.06), (PLINTH + h) * 0.5, sz * (hz - 0.06)), Vector3(0.26, h - PLINTH, 0.26), BEAM, MeshKit.WOOD)
	var levels := [PLINTH + 0.1, h - 0.1]
	if is_inn:
		levels.append(3.0)
	for y in levels:
		var t := 0.2 if y > 1.0 else 0.16
		for sz: float in [-1.0, 1.0]:
			kit.block(Vector3(0, y, sz * (hz + 0.02)), Vector3(size.x + 0.12, t, 0.14), BEAM, MeshKit.WOOD)
		for sx: float in [-1.0, 1.0]:
			kit.block(Vector3(sx * (hx + 0.02), y, 0), Vector3(0.14, t, size.z + 0.12), BEAM, MeshKit.WOOD)
	if not timber:
		return
	# Entramado en las paredes de los costados y atras.
	var storey_top := 3.0 if is_inn else h - 0.1
	for face in ["left", "right", "back"]:
		var fx := _face(face, hx, hz)
		var half := (size.z if face != "back" else size.x) * 0.5
		var stud := half * 0.55
		for s: float in [-1.0, 1.0]:
			kit.box(fx * Transform3D(Basis(), Vector3(s * stud, (PLINTH + storey_top) * 0.5, 0.03)), Vector3(0.16, storey_top - PLINTH, 0.08), BEAM, MeshKit.WOOD)
			# Tornapunta del esquinero al pie derecho.
			var a := Vector2(s * (half - 0.15), PLINTH + 0.15)
			var b := Vector2(s * stud, storey_top - 0.15)
			var mid := (a + b) * 0.5
			var d := b - a
			var tilt := Basis(Vector3.BACK, atan2(d.y, d.x) - PI * 0.5)
			kit.box(fx * Transform3D(tilt, Vector3(mid.x, mid.y, 0.03)), Vector3(0.13, d.length(), 0.07), BEAM, MeshKit.WOOD)


## Techo a dos aguas con la cumbrera de adelante hacia atras (el hastial mira a la plaza).
func _roof(hx: float, hz: float, h: float, roof: Color, wall: Color) -> Dictionary:
	var overhang := 0.45
	var run := hx + overhang
	var rise := 2.8 if is_inn else 2.2
	var length := size.z + overhang * 2.0 + 0.3
	var angle := atan2(rise, run)
	var slope := sqrt(run * run + rise * rise)
	# Hastiales: el triangulo del altillo, en el color de la pared.
	kit.gable(Transform3D(Basis(), Vector3(0, h, 0)), Vector3(size.x, rise * hx / run, size.z), wall, MeshKit.PLASTER)
	var tile_dark := roof.darkened(0.18)
	for side: float in [-1.0, 1.0]:
		var rot := Basis(Vector3.BACK, -side * angle)
		var center := Vector3(side * run * 0.5, h + rise * 0.5 - 0.05, 0)
		kit.box(Transform3D(rot, center), Vector3(slope + 0.1, 0.14, length), tile_dark, MeshKit.TILE)
		# Hiladas de tejas escalonadas (cada una levanta un poco su borde de abajo).
		var rows := 8 if is_inn else 7
		for r in rows:
			var t0 := float(r) / rows
			var along := (t0 + 0.5 / rows) * slope - slope * 0.5
			var p := Vector3(side * (run * 0.5 - cos(angle) * along), h + rise * 0.5 + sin(angle) * along + 0.06, 0)
			var lip := Basis(Vector3.BACK, -side * (angle - 0.05))
			kit.box(Transform3D(lip, p), Vector3(slope / rows + 0.12, 0.06, length - 0.04), roof, MeshKit.TILE)
		# Tablas de borde en los hastiales.
		for sz: float in [-1.0, 1.0]:
			kit.box(Transform3D(rot, center + Vector3(0, 0.02, sz * length * 0.5)), Vector3(slope + 0.14, 0.24, 0.07), BEAM, MeshKit.WOOD)
	# Cumbrera.
	kit.box(Transform3D(Basis(), Vector3(0, h + rise + 0.02, 0)), Vector3(0.34, 0.18, length + 0.06), roof.darkened(0.3), MeshKit.TILE)
	# Ventanita del altillo en el hastial del frente.
	var vent_y := h + rise * 0.32
	var front := _face("front", hx, hz)
	if is_inn:
		_window_at(front, 0.0, vent_y - 0.4, 1.0, 0.85, false, false)
	else:
		_round_vent(front, vent_y)
	return {"run": run, "rise": rise, "angle": angle}


## Chimenea sobre el faldon derecho, hacia atras. Devuelve la boca.
func _chimney(hx: float, hz: float, h: float, roof: Dictionary) -> Vector3:
	var x := hx * 0.45
	var z := -hz * 0.35
	var rise: float = roof.rise
	var run: float = roof.run
	var roof_y: float = h + rise * (1.0 - x / run)
	var top: float = h + rise + 0.9
	var bottom: float = roof_y - 0.5
	kit.block(Vector3(x, (top + bottom) * 0.5, z), Vector3(0.7, top - bottom, 0.7), STONE, MeshKit.MASONRY)
	kit.block(Vector3(x, top + 0.06, z), Vector3(0.86, 0.12, 0.86), STONE_DARK, MeshKit.MASONRY)
	for sx: float in [-1.0, 1.0]:
		kit.block(Vector3(x + sx * 0.24, top + 0.26, z), Vector3(0.1, 0.28, 0.5), STONE_DARK, MeshKit.MASONRY)
	kit.block(Vector3(x, top + 0.44, z), Vector3(0.66, 0.08, 0.6), STONE_DARK, MeshKit.MASONRY)
	kit.block(Vector3(x, top + 0.13, z), Vector3(0.42, 0.02, 0.42), Color(0.05, 0.05, 0.05))
	return Vector3(x, top + 0.5, z)


# --- ventanas y puerta ---------------------------------------------------------------

func _windows(hx: float, hz: float) -> void:
	var front := _face("front", hx, hz)
	var back := _face("back", hx, hz)
	var left := _face("left", hx, hz)
	var right := _face("right", hx, hz)
	if is_inn:
		for u: float in [-2.9, 2.9]:
			_window_at(front, u, 0.95, 1.5, 1.3, false, true)
		for u: float in [-3.3, 3.3]:
			_window_at(front, u, 3.55, 1.0, 1.2, true, true)
		for fx in [left, right, back]:
			for u: float in [-1.9, 1.9]:
				_window_at(fx, u, 1.0, 1.0, 1.2, true, false)
				_window_at(fx, u, 3.55, 1.0, 1.15, true, false)
		return
	for u: float in [-1.85, 1.85]:
		_window_at(front, u, 1.0, 0.9, 1.1, true, rng.randf() < 0.75)
	for fx in [left, right]:
		_window_at(fx, 0.0, 1.0, 0.9, 1.1, true, rng.randf() < 0.35)
	_window_at(back, 0.0, 1.0, 0.9, 1.1, true, false)


## Una ventana en la cara fx, centrada en u, desde la altura v.
func _window_at(fx: Transform3D, u: float, v: float, w: float, h: float, shutters: bool, flowers: bool) -> void:
	var hw := w * 0.5
	# Vidrio (con UV, va al mesh que se enciende).
	glass.panel(fx * Vector3(u - hw, v, 0.025), fx * Vector3(u + hw, v, 0.025), fx * Vector3(u + hw, v + h, 0.025), fx * Vector3(u - hw, v + h, 0.025), Color.WHITE)
	# Marco, dintel y alfeizar.
	for s: float in [-1.0, 1.0]:
		kit.box(fx * Transform3D(Basis(), Vector3(u + s * (hw + 0.05), v + h * 0.5, 0.05)), Vector3(0.1, h + 0.1, 0.12), BEAM, MeshKit.WOOD)
	kit.box(fx * Transform3D(Basis(), Vector3(u, v + h + 0.08, 0.06)), Vector3(w + 0.34, 0.14, 0.14), BEAM, MeshKit.WOOD)
	kit.box(fx * Transform3D(Basis(), Vector3(u, v - 0.05, 0.1)), Vector3(w + 0.36, 0.09, 0.24), STONE_DARK, MeshKit.MASONRY)
	# Parteluz y travesano.
	kit.box(fx * Transform3D(Basis(), Vector3(u, v + h * 0.5, 0.045)), Vector3(0.05, h, 0.05), BEAM, MeshKit.WOOD)
	kit.box(fx * Transform3D(Basis(), Vector3(u, v + h * 0.58, 0.045)), Vector3(w, 0.05, 0.05), BEAM, MeshKit.WOOD)
	if shutters:
		var sw := hw + 0.04
		for s: float in [-1.0, 1.0]:
			var cx: float = u + s * (hw + 0.12 + sw * 0.5)
			kit.box(fx * Transform3D(Basis(), Vector3(cx, v + h * 0.5, 0.04)), Vector3(sw, h + 0.04, 0.05), trim, MeshKit.WOOD)
			for k in 4:
				var y := v + 0.12 + (h - 0.24) * k / 3.0
				kit.box(fx * Transform3D(Basis(), Vector3(cx, y, 0.075)), Vector3(sw - 0.06, 0.05, 0.02), trim.darkened(0.25), MeshKit.WOOD)
			# Bisagras y tope.
			kit.box(fx * Transform3D(Basis(), Vector3(u + s * (hw + 0.13), v + h * 0.2, 0.08)), Vector3(0.12, 0.03, 0.02), IRON, MeshKit.METAL)
			kit.box(fx * Transform3D(Basis(), Vector3(u + s * (hw + 0.13), v + h * 0.8, 0.08)), Vector3(0.12, 0.03, 0.02), IRON, MeshKit.METAL)
	if flowers:
		var box_y := v - 0.2
		kit.box(fx * Transform3D(Basis(), Vector3(u, box_y, 0.18)), Vector3(w + 0.1, 0.2, 0.22), trim.darkened(0.15), MeshKit.WOOD)
		var n := int(w / 0.16)
		for k in n:
			var px := u - hw + 0.08 + (w - 0.16) * k / maxf(n - 1, 1)
			kit.ball(fx * Vector3(px, box_y + 0.14, 0.15 + rng.randf_range(-0.04, 0.04)), 0.09, LEAF, MeshKit.CLOTH)
			if k % 2 == 0 or rng.randf() < 0.5:
				kit.ball(fx * Vector3(px + rng.randf_range(-0.03, 0.03), box_y + 0.22, 0.17), 0.06, FLOWERS[rng.randi() % FLOWERS.size()], MeshKit.CLOTH)


## Ojo de buey con su marco en el hastial.
func _round_vent(fx: Transform3D, y: float) -> void:
	var r := 0.3
	var pts: Array[Vector3] = []
	for k in 8:
		var a := TAU * k / 8.0 + PI / 8.0
		pts.append(Vector3(cos(a) * r, y + sin(a) * r, 0.03))
	for k in 8:
		# Vidrio en gajos para que siga la forma.
		glass.panel(fx * Vector3(0, y, 0.03), fx * Vector3(0, y, 0.03), fx * pts[k], fx * pts[(k + 1) % 8], Color.WHITE)
		var a := TAU * (k + 0.5) / 8.0 + PI / 8.0
		kit.box(fx * Transform3D(Basis(Vector3.BACK, a), Vector3(cos(a) * (r + 0.05), y + sin(a) * (r + 0.05), 0.06)), Vector3(0.1, 0.27, 0.1), BEAM, MeshKit.WOOD)
	kit.box(fx * Transform3D(Basis(), Vector3(0, y, 0.05)), Vector3(0.6, 0.04, 0.04), BEAM, MeshKit.WOOD)


func _door(hz: float) -> void:
	var fx := _face("front", size.x * 0.5, hz)
	var color := trim.darkened(0.1) if rng.randf() < 0.6 else PLANK
	# Tablas verticales con travesanos.
	var planks := 4
	for k in planks:
		var u := -DOOR_W * 0.5 + DOOR_W * (k + 0.5) / planks
		kit.box(fx * Transform3D(Basis(), Vector3(u, DOOR_H * 0.5, 0.04)), Vector3(DOOR_W / planks - 0.015, DOOR_H, 0.08), color.darkened(0.04 * (k % 2)), MeshKit.WOOD)
	for y in [0.4, DOOR_H - 0.45]:
		kit.box(fx * Transform3D(Basis(), Vector3(0, y, 0.09)), Vector3(DOOR_W - 0.1, 0.12, 0.03), color.darkened(0.2), MeshKit.WOOD)
	# Marco, umbral, pomo y bisagras.
	for s: float in [-1.0, 1.0]:
		kit.box(fx * Transform3D(Basis(), Vector3(s * (DOOR_W * 0.5 + 0.08), DOOR_H * 0.5 + 0.05, 0.06)), Vector3(0.16, DOOR_H + 0.1, 0.14), BEAM, MeshKit.WOOD)
	kit.box(fx * Transform3D(Basis(), Vector3(0, DOOR_H + 0.12, 0.07)), Vector3(DOOR_W + 0.44, 0.18, 0.16), BEAM, MeshKit.WOOD)
	kit.box(fx * Transform3D(Basis(), Vector3(0, 0.03, 0.25)), Vector3(DOOR_W + 0.5, 0.06, 0.5), STONE_DARK, MeshKit.MASONRY)
	kit.ball(fx * Vector3(DOOR_W * 0.32, 1.05, 0.13), 0.045, IRON, MeshKit.METAL)
	for y in [0.4, DOOR_H - 0.45]:
		kit.box(fx * Transform3D(Basis(), Vector3(-DOOR_W * 0.3, y, 0.11)), Vector3(0.45, 0.05, 0.02), IRON, MeshKit.METAL)
	# Alero sobre la puerta con dos mensulas.
	var canopy_y := DOOR_H + 0.35
	var canopy := Transform3D(Basis(Vector3.RIGHT, 0.32), Vector3(0, canopy_y, 0.42))
	kit.box(fx * canopy, Vector3(DOOR_W + 0.9, 0.08, 0.9), BEAM, MeshKit.WOOD)
	for r in 3:
		kit.box(fx * canopy.translated_local(Vector3(0, 0.06, -0.3 + r * 0.3)) * Transform3D(Basis(Vector3.RIGHT, -0.06), Vector3.ZERO), Vector3(DOOR_W + 0.95, 0.05, 0.34), Color(0.62, 0.3, 0.22), MeshKit.TILE)
	for s: float in [-1.0, 1.0]:
		kit.box(fx * Transform3D(Basis(Vector3.RIGHT, -0.75), Vector3(s * (DOOR_W * 0.5 + 0.3), canopy_y - 0.25, 0.22)), Vector3(0.08, 0.6, 0.08), BEAM, MeshKit.WOOD)
	# Farol de pared al costado de la puerta.
	var p := _lantern_point(hz)
	var local := fx.affine_inverse() * p
	kit.box(fx * Transform3D(Basis(), Vector3(local.x, local.y + 0.34, 0.2)), Vector3(0.04, 0.04, 0.42), IRON, MeshKit.METAL)
	kit.box(fx * Transform3D(Basis(), Vector3(local.x, local.y + 0.34, 0.02)), Vector3(0.12, 0.2, 0.03), IRON, MeshKit.METAL)
	var base := Transform3D(Basis(), p + Vector3(0, -0.17, 0))
	kit.cylinder(base, 0.1, 0.12, 0.03, 6, IRON, MeshKit.METAL)
	for k in 6:
		var a := TAU * k / 6.0
		kit.block(p + Vector3(cos(a) * 0.11, 0.0, sin(a) * 0.11), Vector3(0.02, 0.3, 0.02), IRON, MeshKit.METAL)
	kit.cylinder(Transform3D(Basis(), p + Vector3(0, 0.15, 0)), 0.15, 0.02, 0.14, 6, IRON, MeshKit.METAL)
	kit.block(p + Vector3(0, 0.31, 0), Vector3(0.04, 0.06, 0.04), IRON, MeshKit.METAL)
	lamp.cylinder(Transform3D(Basis(), p + Vector3(0, -0.14, 0)), 0.095, 0.095, 0.28, 6, Color.WHITE)


func _lantern_point(hz: float) -> Vector3:
	return Vector3(DOOR_W * 0.5 + 0.7, DOOR_H + 0.05, hz + 0.4)


# --- la posada y los letreros ----------------------------------------------------------

func _balcony(hz: float) -> void:
	var fx := _face("front", size.x * 0.5, hz)
	var y := 3.1
	var w := 3.4
	var d := 1.1
	kit.box(fx * Transform3D(Basis(), Vector3(0, y, d * 0.5)), Vector3(w, 0.14, d), BEAM, MeshKit.WOOD)
	for k in 7:
		kit.box(fx * Transform3D(Basis(), Vector3(-w * 0.5 + w * (k + 0.5) / 7.0, y + 0.08, d * 0.5)), Vector3(w / 7.0 - 0.02, 0.03, d - 0.04), PLANK, MeshKit.WOOD)
	for s: float in [-1.0, 1.0]:
		kit.box(fx * Transform3D(Basis(Vector3.RIGHT, 0.78), Vector3(s * (w * 0.5 - 0.2), y - 0.42, 0.42)), Vector3(0.12, 1.1, 0.12), BEAM, MeshKit.WOOD)
	# Baranda: balaustres, pasamanos y esquinas.
	var rail_y := y + 0.55
	var posts := 12
	for k in posts + 1:
		var u := -w * 0.5 + 0.06 + (w - 0.12) * k / posts
		kit.box(fx * Transform3D(Basis(), Vector3(u, y + 0.3, d - 0.06)), Vector3(0.05, 0.5, 0.05), BEAM, MeshKit.WOOD)
	for s: float in [-1.0, 1.0]:
		for k in 4:
			kit.box(fx * Transform3D(Basis(), Vector3(s * (w * 0.5 - 0.06), y + 0.3, 0.1 + (d - 0.2) * k / 3.0)), Vector3(0.05, 0.5, 0.05), BEAM, MeshKit.WOOD)
		kit.box(fx * Transform3D(Basis(), Vector3(s * (w * 0.5 - 0.06), rail_y, d * 0.5)), Vector3(0.09, 0.07, d), BEAM, MeshKit.WOOD)
	kit.box(fx * Transform3D(Basis(), Vector3(0, rail_y, d - 0.06)), Vector3(w, 0.08, 0.1), BEAM, MeshKit.WOOD)
	# Puerta vidriera del primer piso y macetas en el balcon.
	glass.panel(fx * Vector3(-0.5, y + 0.1, 0.025), fx * Vector3(0.5, y + 0.1, 0.025), fx * Vector3(0.5, y + 2.0, 0.025), fx * Vector3(-0.5, y + 2.0, 0.025), Color.WHITE)
	for s: float in [-1.0, 1.0]:
		kit.box(fx * Transform3D(Basis(), Vector3(s * 0.56, y + 1.05, 0.05)), Vector3(0.12, 2.0, 0.12), BEAM, MeshKit.WOOD)
	kit.box(fx * Transform3D(Basis(), Vector3(0, y + 2.08, 0.06)), Vector3(1.3, 0.14, 0.14), BEAM, MeshKit.WOOD)
	kit.box(fx * Transform3D(Basis(), Vector3(0, y + 1.05, 0.045)), Vector3(0.05, 1.9, 0.05), BEAM, MeshKit.WOOD)
	for u: float in [-1.2, 1.2]:
		_pot(fx * Vector3(u, y + 0.08, 0.5))


## Letrero colgado de una mensula en la esquina del frente.
func _sign(hx: float, hz: float, icon: String) -> void:
	var fx := _face("front", hx, hz)
	var u := hx - 0.7
	var y := 2.9 if is_inn else 2.65
	kit.box(fx * Transform3D(Basis(), Vector3(u, y + 0.5, 0.55)), Vector3(0.06, 0.06, 1.1), IRON, MeshKit.METAL)
	kit.box(fx * Transform3D(Basis(Vector3.RIGHT, 0.75), Vector3(u, y + 0.2, 0.3)), Vector3(0.04, 0.04, 0.8), IRON, MeshKit.METAL)
	var board := fx * Transform3D(Basis(), Vector3(u, y, 0.78))
	for s: float in [-0.3, 0.3]:
		kit.box(board * Transform3D(Basis(), Vector3(0, 0.38, s)), Vector3(0.02, 0.26, 0.02), IRON, MeshKit.METAL)
	kit.box(board, Vector3(0.07, 0.56, 0.78), PLANK.darkened(0.2), MeshKit.WOOD)
	kit.box(board, Vector3(0.09, 0.48, 0.7), Color(0.86, 0.8, 0.66), MeshKit.PLAIN)
	for side: float in [-1.0, 1.0]:
		var face := board * Transform3D(Basis(Vector3.UP, side * PI * 0.5), Vector3(side * 0.05, 0, 0))
		if icon == "inn":
			# Jarra con espuma.
			kit.cylinder(face * Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0, -0.12, 0)), 0.1, 0.1, 0.01, 8, Color(0.62, 0.4, 0.18))
			kit.box(face * Transform3D(Basis(), Vector3(0, -0.02, 0.005)), Vector3(0.2, 0.22, 0.01), Color(0.72, 0.48, 0.2))
			kit.box(face * Transform3D(Basis(), Vector3(0, 0.12, 0.007)), Vector3(0.24, 0.07, 0.012), Color(0.96, 0.94, 0.86))
			kit.box(face * Transform3D(Basis(), Vector3(0.14, -0.02, 0.006)), Vector3(0.05, 0.14, 0.01), Color(0.62, 0.4, 0.18))
		else:
			# Rosa de los vientos.
			for k in 4:
				var a := PI * 0.5 * k
				kit.box(face * Transform3D(Basis(Vector3.BACK, a + PI * 0.25), Vector3(0, 0, 0.006)), Vector3(0.05, 0.36, 0.01), Color(0.2, 0.3, 0.45))
			kit.box(face * Transform3D(Basis(Vector3.BACK, 0.0), Vector3(0, 0, 0.008)), Vector3(0.06, 0.42, 0.01), Color(0.7, 0.2, 0.18))
			kit.box(face * Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(0, 0, 0.008)), Vector3(0.06, 0.42, 0.01), Color(0.2, 0.3, 0.45))


# --- cosas alrededor ----------------------------------------------------------------

## Barriles, cajas, lena bajo el alero y bancos, contra las paredes de los costados y atras.
func _clutter(hx: float, hz: float) -> void:
	var left := _face("left", hx, hz)
	var right := _face("right", hx, hz)
	var back := _face("back", hx, hz)
	# Lena apilada bajo el alero: en un costado hacia atras (en la posada, atras).
	var on_right := rng.randf() < 0.5
	var wood_side := right if on_right else left
	var other := left if on_right else right
	if is_inn:
		_woodpile(back, 0.0)
	else:
		_woodpile(wood_side, (hz - 1.15) * (1.0 if on_right else -1.0))
	# Barril con tapa y una caja en el otro costado, hacia la esquina de atras.
	var toward_back := -1.0 if on_right else 1.0
	var u := hz * 0.55 * toward_back
	_barrel(other * Vector3(u, 0.0, 0.5))
	if rng.randf() < 0.7:
		_crate(other * Vector3(u + 0.85 * toward_back, 0.0, 0.45), rng.randf_range(-0.3, 0.3))
	# Atras: un tonel de lluvia o una pila de cajas.
	if is_inn:
		_barrel(back * Vector3(-size.x * 0.3, 0.0, 0.5))
	elif rng.randf() < 0.5:
		_barrel(back * Vector3(-size.x * 0.3, 0.0, 0.5))
	else:
		_crate(back * Vector3(size.x * 0.25, 0.0, 0.45), 0.2)
		_crate(back * Vector3(size.x * 0.25 + 0.05, 0.62, 0.45), -0.15, 0.5)
	# Un banco bajo una ventana del frente y macetas en las esquinas.
	var front := _face("front", hx, hz)
	if not is_inn and rng.randf() < 0.55:
		_bench(front, -1.85 if rng.randf() < 0.5 else 1.85)
	for s: float in [-1.0, 1.0]:
		if rng.randf() < 0.6:
			_pot(front * Vector3(s * (hx - 0.35), 0.0, 0.45))


func _woodpile(fx: Transform3D, u: float) -> void:
	var span := 1.5
	var d := 0.55
	kit.box(fx * Transform3D(Basis(), Vector3(u, 0.05, d * 0.5 + 0.05)), Vector3(span + 0.1, 0.1, d + 0.1), BEAM, MeshKit.WOOD)
	for row in 4:
		var n := 6 - (row % 2)
		for k in n:
			var x := u - span * 0.5 + 0.15 + (span - 0.3) * k / float(maxi(n - 1, 1)) + (0.08 if row % 2 else 0.0)
			var log_xf := fx * Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(x, 0.22 + row * 0.2, 0.05))
			kit.cylinder(log_xf, 0.1, 0.1, d, 6, Color(0.55, 0.42, 0.3).darkened(rng.randf() * 0.2), MeshKit.WOOD)
	# Techito de tablas sobre la lena.
	kit.box(fx * Transform3D(Basis(Vector3.RIGHT, 0.35), Vector3(u, 1.25, 0.45)), Vector3(span + 0.4, 0.06, 0.95), PLANK.darkened(0.2), MeshKit.WOOD)
	props_shapes.append([_to_house(fx, Vector3(u, 0.5, 0.35)), _dims(fx, Vector3(span + 0.1, 1.0, 0.7))])


func _barrel(p: Vector3) -> void:
	var xf := Transform3D(Basis(Vector3.UP, rng.randf() * TAU), p)
	var wood := Color(0.5, 0.34, 0.2).darkened(rng.randf() * 0.15)
	kit.cylinder(xf, 0.32, 0.36, 0.45, 10, wood, MeshKit.WOOD, true, false)
	kit.cylinder(xf.translated_local(Vector3(0, 0.45, 0)), 0.36, 0.32, 0.45, 10, wood, MeshKit.WOOD, true, true)
	kit.cylinder(xf, 0.32, 0.32, 0.01, 10, wood, MeshKit.WOOD)
	for y: float in [0.12, 0.42, 0.78]:
		var r := 0.33 + (0.035 if y == 0.42 else 0.01)
		kit.cylinder(xf.translated_local(Vector3(0, y, 0)), r, r, 0.05, 10, IRON, MeshKit.METAL, true, false)
	props_shapes.append([p + Vector3(0, 0.45, 0), Vector3(0.7, 0.9, 0.7)])


func _crate(p: Vector3, yaw: float, scale: float = 0.6) -> void:
	var xf := Transform3D(Basis(Vector3.UP, yaw), p + Vector3(0, scale * 0.5, 0))
	var c := Color(0.62, 0.48, 0.3).darkened(rng.randf() * 0.15)
	var edge := c.darkened(0.25)
	var h := scale * 0.5
	kit.box(xf, Vector3.ONE * (scale - 0.04), c, MeshKit.WOOD)
	# Listones en las aristas.
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			kit.box(xf.translated_local(Vector3(sx * (h - 0.03), 0, sz * (h - 0.03))), Vector3(0.07, scale, 0.07), edge, MeshKit.WOOD)
		for sy: float in [-1.0, 1.0]:
			kit.box(xf.translated_local(Vector3(sx * (h - 0.03), sy * (h - 0.03), 0)), Vector3(0.07, 0.07, scale), edge, MeshKit.WOOD)
			kit.box(xf.translated_local(Vector3(0, sy * (h - 0.03), sx * (h - 0.03))), Vector3(scale, 0.07, 0.07), edge, MeshKit.WOOD)
	props_shapes.append([p + Vector3(0, h, 0), Vector3(scale, scale, scale)])


func _bench(fx: Transform3D, u: float) -> void:
	var seat := fx * Vector3(u, 0.45, 0.45)
	var b := Transform3D(fx.basis, seat)
	kit.box(b, Vector3(1.5, 0.07, 0.42), PLANK, MeshKit.WOOD)
	kit.box(b.translated_local(Vector3(0, 0.36, -0.18)), Vector3(1.5, 0.22, 0.05), PLANK, MeshKit.WOOD)
	for s: float in [-1.0, 1.0]:
		kit.box(b.translated_local(Vector3(s * 0.62, -0.23, 0)), Vector3(0.07, 0.45, 0.38), BEAM, MeshKit.WOOD)
	props_shapes.append([_to_house(fx, Vector3(u, 0.45, 0.45)), _dims(fx, Vector3(1.5, 0.9, 0.42))])


## Maceta de barro con una planta.
func _pot(p: Vector3) -> void:
	var clay := Color(0.7, 0.4, 0.26)
	kit.cylinder(Transform3D(Basis(), p), 0.16, 0.22, 0.34, 8, clay, MeshKit.PLAIN, true)
	kit.cylinder(Transform3D(Basis(), p + Vector3(0, 0.32, 0)), 0.24, 0.24, 0.05, 8, clay.darkened(0.1), MeshKit.PLAIN, true)
	for k in 5:
		var a := TAU * k / 5.0 + rng.randf()
		kit.ball(p + Vector3(cos(a) * 0.1, 0.48 + rng.randf() * 0.12, sin(a) * 0.1), 0.13, LEAF.darkened(rng.randf() * 0.2), MeshKit.CLOTH)
	for k in 3:
		var a := TAU * k / 3.0 + rng.randf()
		kit.ball(p + Vector3(cos(a) * 0.12, 0.62, sin(a) * 0.12), 0.06, FLOWERS[rng.randi() % FLOWERS.size()], MeshKit.CLOTH)
	props_shapes.append([p + Vector3(0, 0.3, 0), Vector3(0.45, 0.6, 0.45)])


# --- utilidades -------------------------------------------------------------------------

## Transformacion de una cara: origen en el plano de la pared (a la altura
## del suelo), +X a lo largo de la pared y +Z hacia afuera.
func _face(face: String, hx: float, hz: float) -> Transform3D:
	match face:
		"back":
			return Transform3D(Basis(Vector3.UP, PI), Vector3(0, 0, -hz))
		"right":
			return Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(hx, 0, 0))
		"left":
			return Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(-hx, 0, 0))
	return Transform3D(Basis(), Vector3(0, 0, hz))


func _to_house(fx: Transform3D, local: Vector3) -> Vector3:
	return fx * local


## Tamano de una caja de la cara pasado a los ejes de la casa.
func _dims(fx: Transform3D, d: Vector3) -> Vector3:
	var x := (fx.basis * Vector3(d.x, 0, 0)).abs()
	var z := (fx.basis * Vector3(0, 0, d.z)).abs()
	return Vector3(x.x + z.x, d.y, x.z + z.z)


func _shape(body: StaticBody3D, pos: Vector3, dims: Vector3) -> void:
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = dims
	shape.shape = box
	shape.position = pos
	body.add_child(shape)
