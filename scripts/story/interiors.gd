class_name Interiors
extends Node3D
## Los tres interiores que usa la historia: la posada de Marisol (con la cama
## para pasar la noche), el taller de Elias (su libreta y el mapa en blanco) y
## el faro de Ulises (la escalera sube a la galeria de la linterna). Las demas
## casas quedan cerradas.
##
## Cada interior es una habitacion armada muy por debajo de la isla, justo
## bajo su puerta. Entrar y salir es un fundido a negro y un salto de Lia.
##
## Los muebles y objetos se arman con MeshKit (un solo mesh por cuarto); las
## colisiones son cajas simples. Por las ventanas entra la luz del dia o la
## oscuridad de la noche segun la hora, y adentro alumbran el fuego de la
## chimenea, las velas y los faroles.

signal entered(id: String)
signal exited(id: String)
signal sleep_requested
signal notebook_read

## Profundidad de las habitaciones bajo la isla.
const DEPTH: float = -400.0
const WALL := Color(0.86, 0.78, 0.64)
const WALL_DARK := Color(0.62, 0.5, 0.38)
const FLOOR := Color(0.5, 0.36, 0.24)
const WOOD := Color(0.42, 0.29, 0.19)
const WOOD_LIGHT := Color(0.58, 0.42, 0.27)
const BEAM := Color(0.3, 0.2, 0.13)
const CLOTH := Color(0.72, 0.3, 0.26)
const PAPER := Color(0.95, 0.91, 0.8)
const LAMP := Color(1.0, 0.78, 0.45)
const STONE := Color(0.56, 0.54, 0.5)
const IRON := Color(0.16, 0.16, 0.17)
const BRASS := Color(0.78, 0.6, 0.3)
const GLASS_JARS: Array[Color] = [Color(0.85, 0.6, 0.3), Color(0.5, 0.7, 0.4), Color(0.8, 0.4, 0.4), Color(0.45, 0.55, 0.75), Color(0.9, 0.82, 0.45)]
const BOOKS: Array[Color] = [Color(0.55, 0.18, 0.16), Color(0.2, 0.32, 0.5), Color(0.25, 0.42, 0.28), Color(0.6, 0.45, 0.2), Color(0.35, 0.22, 0.35), Color(0.75, 0.68, 0.5)]

## Cada interior: nombre, ancla de la puerta afuera (de Villagers), tamano.
const ROOMS := {
	"posada": {"name": "Posada de Marisol", "door": "posada_door", "size": Vector3(12.0, 4.0, 9.0)},
	"taller": {"name": "Taller de Elías", "door": "casa_1_door", "size": Vector3(10.0, 4.0, 8.0)},
	"faro": {"name": "Faro de Ulises", "door": "lighthouse_door", "size": Vector3(8.0, 5.0, 8.0)},
}

var player: Player
var overlay: CinemaOverlay
var kiko: Kiko
## Reloj del mundo (para la luz de las ventanas).
var day_night: DayNight
## Interior donde esta Lia, o vacio.
var current: String = ""
## Puertas de afuera y puntos de entrada adentro.
var outside: Dictionary = {}
var inside: Dictionary = {}
var outside_facing: Dictionary = {}
## Donde esta la puerta de cada interior (lo que se toca con E afuera).
var door_points: Dictionary = {}
var gallery_point: Vector3
var busy: bool = false
## Luces de cada cuarto: sun (la que entra por la ventana), lamps (faroles y
## velas, mas fuertes de noche) y flicker (las que titilan, con su energia base).
var room_lights: Dictionary = {}

var _kit: MeshKit
var _glass: MeshKit
var _flames: MeshKit
var _rng := RandomNumberGenerator.new()
var _window_mat: StandardMaterial3D
var _time: float = 0.0


func setup(who: Player, cinema: CinemaOverlay, guardian: Kiko, anchors: Dictionary, lighthouse_root: Node3D) -> void:
	player = who
	overlay = cinema
	kiko = guardian
	var plaza: Vector3 = anchors.plaza
	var lh := lighthouse_root.global_position
	for id in ROOMS:
		var door: Vector3 = anchors[ROOMS[id].door]
		outside[id] = door
		# Las casas miran a la plaza; el faro, hacia afuera de la torre.
		var away := (plaza - door) if id != "faro" else (door - lh)
		outside_facing[id] = atan2(-away.x, -away.z)
		var door_at := door - away.normalized() * 1.0
		if id == "faro":
			# La puerta del faro esta en la torre misma.
			var flat := Vector3(door.x - lh.x, 0, door.z - lh.z).normalized()
			door_at = Vector3(lh.x, door.y, lh.z) + flat * 3.7
		door_points[id] = door_at
		_build_door(id, door_at)
		_build_room(id, door)
	# La galeria del faro, arriba, alrededor de la linterna.
	gallery_point = lh + Vector3(0.0, 14.45, 3.2)
	_build_gallery(lighthouse_root)
	var down := Interactable.new()
	down.prompt = "Bajar al faro"
	down.radius = 2.2
	down.priority = 1.0
	lighthouse_root.add_child(down)
	down.global_position = gallery_point + Vector3(0.6, 0.5, 0.0)
	down.interacted.connect(func(_by: Player) -> void: travel("faro", inside.faro))
	_update_light(0.0)


func room_center(id: String) -> Vector3:
	var door: Vector3 = outside[id]
	return Vector3(door.x, DEPTH, door.z)


## Entra a un interior.
func enter(id: String) -> void:
	await travel(id, inside[id])


## Sale del interior actual a su puerta.
func exit() -> void:
	if current == "":
		return
	var door: Vector3 = outside[current]
	await travel("", door + Vector3(0, 0.1, 0))


## Lleva a Lia a un punto con un fundido. id vacio = afuera.
func travel(id: String, point: Vector3) -> void:
	if busy:
		return
	busy = true
	player.input_enabled = false
	Game.sound().play_sfx("door_open", null, -3.0)
	overlay.fade_to(1.0, 0.3)
	await _wait(0.32)
	var previous := current
	current = id
	player.in_interior = id != ""
	var facing := player.model.rotation.y
	if id != "":
		facing = 0.0
	elif previous != "" and point.distance_to(outside[previous]) < 2.0:
		# Al salir mira hacia afuera de la puerta.
		facing = outside_facing[previous]
	player.teleport(point, facing)
	if kiko and kiko.is_awake:
		if id != "" and previous == "":
			kiko.hold_at(outside[id])
		elif id == "":
			kiko.release()
			kiko.catch_up()
	_update_light(0.0)
	overlay.fade_to(0.0, 0.3)
	player.input_enabled = true
	busy = false
	if previous != "" and previous != id:
		exited.emit(previous)
	if id != "" and id != previous:
		entered.emit(id)


func _wait(time: float) -> void:
	var t := 0.0
	while t < time:
		await get_tree().process_frame
		t += get_process_delta_time()


func _process(delta: float) -> void:
	_time += delta
	if current != "":
		_update_light(delta)


## Luz del dia por las ventanas, faroles mas fuertes de noche y el fuego que titila.
func _update_light(_delta: float) -> void:
	var day := day_night.daylight() if day_night else 1.0
	if _window_mat:
		var night_sky := Color(0.05, 0.08, 0.16)
		var day_sky := Color(0.78, 0.88, 1.0)
		_window_mat.emission = night_sky.lerp(day_sky, day)
		_window_mat.emission_energy_multiplier = lerpf(0.6, 2.2, day)
	for id in room_lights:
		if current != "" and id != current:
			continue
		var lights: Dictionary = room_lights[id]
		for sun in lights.sun:
			var s := sun as Light3D
			s.light_energy = lerpf(0.25, 2.6, day)
			s.light_color = Color(0.55, 0.65, 0.95).lerp(Color(1.0, 0.95, 0.85), day)
		for entry in lights.lamps:
			var l: Light3D = entry[0]
			l.light_energy = entry[1] * lerpf(1.0, 0.55, day)
		for entry in lights.flicker:
			var f: Light3D = entry[0]
			var base: float = entry[1]
			var n := sin(_time * 11.0 + f.get_instance_id() % 7) * 0.5 + sin(_time * 7.3) * 0.3 + sin(_time * 17.0) * 0.2
			f.light_energy = base * (0.86 + n * 0.12)


# --- construccion ---------------------------------------------------------------------

func _build_door(id: String, door: Vector3) -> void:
	var it := Interactable.new()
	it.name = id.to_pascal_case() + "Door"
	it.prompt = "Entrar a: %s"
	it.prompt_arg = ROOMS[id].name
	it.radius = 2.4
	# Si alguien esta parado en la puerta, hablarle gana.
	it.priority = -0.5
	add_child(it)
	it.global_position = door + Vector3(0, 1.0, 0)
	it.interacted.connect(func(_by: Player) -> void: enter(id))


func _build_room(id: String, door: Vector3) -> void:
	var size: Vector3 = ROOMS[id].size
	var root := Node3D.new()
	root.name = id.to_pascal_case() + "Room"
	add_child(root)
	root.global_position = Vector3(door.x, DEPTH, door.z)
	_rng.seed = id.hash()
	_kit = MeshKit.new(id.hash())
	_glass = MeshKit.new(1)
	_flames = MeshKit.new(2)
	room_lights[id] = {"sun": [], "lamps": [], "flicker": []}
	var h := size * 0.5
	# Piso, techo y paredes (con colision).
	_collide(root, Vector3(0, -0.25, 0), Vector3(size.x, 0.5, size.z))
	_collide(root, Vector3(0, size.y + 0.25, 0), Vector3(size.x, 0.5, size.z))
	_collide(root, Vector3(0, h.y, -h.z - 0.25), Vector3(size.x, size.y, 0.5))
	_collide(root, Vector3(0, h.y, h.z + 0.25), Vector3(size.x, size.y, 0.5))
	_collide(root, Vector3(-h.x - 0.25, h.y, 0), Vector3(0.5, size.y, size.z))
	_collide(root, Vector3(h.x + 0.25, h.y, 0), Vector3(0.5, size.y, size.z))
	_shell(size, id == "faro")
	# Puerta de salida en la pared sur.
	_inner_door(Vector3(0, 0, h.z))
	inside[id] = root.global_position + Vector3(0, 0.1, h.z - 1.6)
	var exit_it := Interactable.new()
	exit_it.prompt = "Salir"
	exit_it.radius = 2.0
	exit_it.priority = 0.5
	exit_it.position = Vector3(0, 1.0, h.z - 0.6)
	exit_it.interacted.connect(func(_by: Player) -> void: exit())
	root.add_child(exit_it)
	match id:
		"posada":
			_furnish_posada(root, size)
		"taller":
			_furnish_taller(root, size)
		"faro":
			_furnish_faro(root, size)
	root.add_child(_kit.instance(WorldMaterials.props(), "Furniture"))
	if not _glass.is_empty():
		var g := _glass.instance(_window_material(), "WindowGlass")
		g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(g)
	if not _flames.is_empty():
		var fl := _flames.instance(FireFX.candle_material(), "CandleFlames")
		fl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(fl)


## Piso de tablas, paredes de revoque con friso de madera, zocalo, molduras,
## techo de tablas con vigas y mensulas. round = esquinas ochavadas (faro).
func _shell(size: Vector3, round_room: bool) -> void:
	var h := size * 0.5
	var z := -h.z
	while z < h.z - 0.01:
		var w := minf(0.24, h.z - z)
		var c := FLOOR.darkened(_rng.randf() * 0.15).lightened(_rng.randf() * 0.04)
		_kit.block(Vector3(0, -0.02, z + w * 0.5), Vector3(size.x, 0.04, w - 0.012), c, MeshKit.WOOD)
		z += w
	var wall := WALL if not round_room else Color(0.9, 0.88, 0.84)
	for f in _faces(size):
		var fx: Transform3D = f[0]
		var span: float = f[1]
		_kit.box(fx * Transform3D(Basis(), Vector3(0, h.y, -0.05)), Vector3(span, size.y, 0.1), wall, MeshKit.PLASTER)
		# Friso de tablas verticales hasta 1 m, con su moldura.
		var n := int(span / 0.2)
		for k in n:
			var u := -span * 0.5 + (k + 0.5) * span / n
			_kit.box(fx * Transform3D(Basis(), Vector3(u, 0.5, 0.01)), Vector3(span / n - 0.012, 1.0, 0.04), WALL_DARK.darkened(_rng.randf() * 0.1), MeshKit.WOOD)
		_kit.box(fx * Transform3D(Basis(), Vector3(0, 1.02, 0.04)), Vector3(span, 0.06, 0.08), BEAM, MeshKit.WOOD)
		_kit.box(fx * Transform3D(Basis(), Vector3(0, 0.06, 0.04)), Vector3(span, 0.12, 0.06), BEAM, MeshKit.WOOD)
		_kit.box(fx * Transform3D(Basis(), Vector3(0, size.y - 0.08, 0.04)), Vector3(span, 0.14, 0.1), BEAM, MeshKit.WOOD)
	# Techo de tablas y vigas de lado a lado, con mensulas en las paredes.
	_kit.block(Vector3(0, size.y + 0.02, 0), Vector3(size.x, 0.04, size.z), WOOD, MeshKit.WOOD)
	var x := -h.x + 1.0
	while x < h.x - 0.5:
		_kit.block(Vector3(x, size.y - 0.14, 0), Vector3(0.24, 0.28, size.z), BEAM, MeshKit.WOOD)
		for s: float in [-1.0, 1.0]:
			_kit.box(Transform3D(Basis(Vector3.RIGHT, s * 0.7), Vector3(x, size.y - 0.55, s * (h.z - 0.3))), Vector3(0.18, 0.7, 0.16), BEAM, MeshKit.WOOD)
		x += 1.7
	if round_room:
		# Esquinas ochavadas para que el cuarto se sienta redondo, como la torre.
		var c := 1.3
		for sx: float in [-1.0, 1.0]:
			for sz: float in [-1.0, 1.0]:
				var center := Vector3(sx * (h.x - c * 0.5), h.y, sz * (h.z - c * 0.5))
				var yaw := atan2(-sx, -sz)
				_kit.box(Transform3D(Basis(Vector3.UP, yaw), center), Vector3(c * 1.42, size.y, 0.12), wall, MeshKit.PLASTER)
				_kit.box(Transform3D(Basis(Vector3.UP, yaw), center + Vector3(0, 0.5 - h.y, 0)), Vector3(c * 1.42, 1.0, 0.16), WALL_DARK, MeshKit.WOOD)


## Cada pared como cara: origen en la pared (a la altura del piso), +Z hacia adentro.
func _faces(size: Vector3) -> Array:
	var h := size * 0.5
	return [
		[Transform3D(Basis(), Vector3(0, 0, -h.z)), size.x],
		[Transform3D(Basis(Vector3.UP, PI), Vector3(0, 0, h.z)), size.x],
		[Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(-h.x, 0, 0)), size.z],
		[Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(h.x, 0, 0)), size.z],
	]


## Cara de la pared pedida ("north", "south", "west", "east").
func _wall(size: Vector3, side: String) -> Transform3D:
	var f := _faces(size)
	match side:
		"south":
			return f[1][0]
		"west":
			return f[2][0]
		"east":
			return f[3][0]
	return f[0][0]


## Puerta de tablas con marco en la pared sur (p en el plano de la pared).
func _inner_door(p: Vector3) -> void:
	var fx := Transform3D(Basis(Vector3.UP, PI), p)
	for k in 5:
		var u := -0.6 + 1.2 * (k + 0.5) / 5.0
		_kit.box(fx * Transform3D(Basis(), Vector3(u, 1.1, 0.04)), Vector3(0.23, 2.2, 0.06), WOOD.darkened(0.05 * (k % 2)), MeshKit.WOOD)
	for y: float in [0.45, 1.75]:
		_kit.box(fx * Transform3D(Basis(), Vector3(0, y, 0.08)), Vector3(1.1, 0.12, 0.03), BEAM, MeshKit.WOOD)
	for s: float in [-1.0, 1.0]:
		_kit.box(fx * Transform3D(Basis(), Vector3(s * 0.7, 1.15, 0.06)), Vector3(0.16, 2.3, 0.12), BEAM, MeshKit.WOOD)
	_kit.box(fx * Transform3D(Basis(), Vector3(0, 2.35, 0.06)), Vector3(1.56, 0.16, 0.12), BEAM, MeshKit.WOOD)
	_kit.ball(fx * Vector3(-0.42, 1.05, 0.12), 0.045, IRON, MeshKit.METAL)
	_kit.box(fx * Transform3D(Basis(), Vector3(-0.42, 1.05, 0.1)), Vector3(0.05, 0.22, 0.02), IRON, MeshKit.METAL)
	# Felpudo.
	_kit.box(fx * Transform3D(Basis(), Vector3(0, 0.012, 0.7)), Vector3(1.2, 0.02, 0.7), Color(0.55, 0.42, 0.25), MeshKit.CLOTH)


## Ventana con marco, parteluz, alfeizar, cortinas y la luz que entra.
func _window(root: Node3D, fx: Transform3D, u: float, v: float, w: float, h: float, curtain: Color) -> void:
	var hw := w * 0.5
	_glass.panel(fx * Vector3(u - hw, v, 0.02), fx * Vector3(u + hw, v, 0.02), fx * Vector3(u + hw, v + h, 0.02), fx * Vector3(u - hw, v + h, 0.02), Color.WHITE)
	for s: float in [-1.0, 1.0]:
		_kit.box(fx * Transform3D(Basis(), Vector3(u + s * (hw + 0.05), v + h * 0.5, 0.06)), Vector3(0.1, h + 0.1, 0.1), BEAM, MeshKit.WOOD)
	_kit.box(fx * Transform3D(Basis(), Vector3(u, v + h + 0.06, 0.06)), Vector3(w + 0.3, 0.12, 0.12), BEAM, MeshKit.WOOD)
	_kit.box(fx * Transform3D(Basis(), Vector3(u, v - 0.04, 0.12)), Vector3(w + 0.3, 0.07, 0.24), WOOD_LIGHT, MeshKit.WOOD)
	_kit.box(fx * Transform3D(Basis(), Vector3(u, v + h * 0.5, 0.05)), Vector3(0.05, h, 0.04), BEAM, MeshKit.WOOD)
	_kit.box(fx * Transform3D(Basis(), Vector3(u, v + h * 0.55, 0.05)), Vector3(w, 0.05, 0.04), BEAM, MeshKit.WOOD)
	# Barral y cortinas recogidas a los lados, con pliegues.
	_kit.box(fx * Transform3D(Basis(), Vector3(u, v + h + 0.22, 0.14)), Vector3(w + 0.8, 0.04, 0.04), IRON, MeshKit.METAL)
	for s: float in [-1.0, 1.0]:
		for k in 4:
			var cu := u + s * (hw + 0.12 + k * 0.07)
			_kit.box(fx * Transform3D(Basis(Vector3.BACK, s * 0.04), Vector3(cu, v + h * 0.5 + 0.1, 0.16 + (k % 2) * 0.03)), Vector3(0.09, h + 0.3, 0.05), curtain.darkened((k % 2) * 0.12), MeshKit.CLOTH)
		_kit.box(fx * Transform3D(Basis(), Vector3(u + s * (hw + 0.22), v + h * 0.45, 0.2)), Vector3(0.36, 0.05, 0.06), curtain.darkened(0.3), MeshKit.CLOTH)
	# Luz del dia que entra por la ventana.
	var sun := SpotLight3D.new()
	var inside_dir := fx.basis * Vector3(0, -0.45, 1).normalized()
	var origin := fx * Vector3(u, v + h + 0.4, -0.6)
	sun.position = origin
	root.add_child(sun)
	sun.look_at_from_position(origin, origin + inside_dir, Vector3.UP if absf(inside_dir.y) < 0.95 else Vector3.BACK)
	sun.position = origin
	sun.spot_range = 9.0
	sun.spot_angle = 38.0
	sun.spot_attenuation = 0.8
	sun.light_energy = 2.0
	sun.shadow_enabled = false
	room_lights[room_lights.keys().back()].sun.append(sun)


## Farol colgado de una viga, con luz.
func _hanging_lantern(root: Node3D, p: Vector3, ceiling: float, energy: float, shadow: bool = false) -> void:
	_kit.block(Vector3(p.x, (ceiling + p.y + 0.35) * 0.5, p.z), Vector3(0.025, ceiling - p.y - 0.35, 0.025), IRON, MeshKit.METAL)
	_kit.cylinder(Transform3D(Basis(), p + Vector3(0, -0.2, 0)), 0.13, 0.15, 0.04, 6, IRON, MeshKit.METAL)
	for k in 6:
		var a := TAU * k / 6.0
		_kit.block(p + Vector3(cos(a) * 0.14, 0.0, sin(a) * 0.14), Vector3(0.02, 0.38, 0.02), IRON, MeshKit.METAL)
	_kit.cylinder(Transform3D(Basis(), p + Vector3(0, 0.19, 0)), 0.18, 0.03, 0.16, 6, IRON, MeshKit.METAL)
	_flames.cylinder(Transform3D(Basis(), p + Vector3(0, -0.15, 0)), 0.1, 0.1, 0.3, 6, Color.WHITE)
	var light := OmniLight3D.new()
	light.position = p
	light.light_color = LAMP
	light.light_energy = energy
	light.omni_range = 7.5
	light.omni_attenuation = 1.1
	light.shadow_enabled = shadow
	root.add_child(light)
	room_lights[room_lights.keys().back()].lamps.append([light, energy])


## Vela en su platito; con light agrega una luz chica que titila.
func _candle(root: Node3D, p: Vector3, light: bool = false, tall: float = 0.16) -> void:
	_kit.cylinder(Transform3D(Basis(), p), 0.07, 0.07, 0.015, 8, BRASS, MeshKit.METAL)
	_kit.cylinder(Transform3D(Basis(), p + Vector3(0, 0.015, 0)), 0.03, 0.03, tall, 6, Color(0.95, 0.92, 0.8), MeshKit.PLAIN, true)
	_flames.ball(p + Vector3(0, tall + 0.05, 0), 0.025, Color.WHITE)
	if light:
		var l := OmniLight3D.new()
		l.position = p + Vector3(0, tall + 0.12, 0)
		l.light_color = Color(1.0, 0.7, 0.4)
		l.light_energy = 0.7
		l.omni_range = 3.5
		root.add_child(l)
		room_lights[room_lights.keys().back()].flicker.append([l, 0.7])


# --- la posada ----------------------------------------------------------------------

func _furnish_posada(root: Node3D, size: Vector3) -> void:
	var h := size * 0.5
	# La cama de Lia, en la esquina del fondo.
	var bed := Vector3(h.x - 1.4, 0, -h.z + 1.6)
	_collide(root, bed + Vector3(0, 0.3, 0), Vector3(2.0, 0.6, 2.8))
	_bed(bed, Color(0.36, 0.48, 0.62))
	var it := _interact(root, bed + Vector3(-1.4, 0.8, 0.4), "Dormir hasta la mañana")
	it.interacted.connect(func(_by: Player) -> void: sleep_requested.emit())
	# Mesita de luz con vela, y alfombra junto a la cama.
	var stand := Vector3(h.x - 2.85, 0, -h.z + 0.45)
	_kit.block(stand + Vector3(0, 0.3, 0), Vector3(0.55, 0.6, 0.5), WOOD, MeshKit.WOOD)
	_kit.block(stand + Vector3(0, 0.62, 0), Vector3(0.6, 0.04, 0.55), WOOD_LIGHT, MeshKit.WOOD)
	_kit.block(stand + Vector3(0, 0.38, 0.26), Vector3(0.4, 0.14, 0.02), WOOD_LIGHT, MeshKit.WOOD)
	_candle(root, stand + Vector3(0.1, 0.64, 0.0), true)
	_kit.block(stand + Vector3(-0.12, 0.69, 0.05), Vector3(0.18, 0.06, 0.24), Color(0.5, 0.2, 0.18), MeshKit.CLOTH)
	_rug(Vector3(h.x - 3.0, 0.0, -h.z + 2.2), Vector2(1.4, 2.2), Color(0.62, 0.3, 0.25), Color(0.9, 0.78, 0.5))
	# Mostrador de la pulperia: tablero, frente de paneles, jarras, barril con canilla.
	var bar := Vector3(-h.x + 1.0, 0, 0)
	_collide(root, bar + Vector3(0, 0.55, 0), Vector3(1.2, 1.1, 5.0))
	_kit.block(bar + Vector3(0.05, 0.52, 0), Vector3(1.0, 1.04, 4.9), WOOD, MeshKit.WOOD)
	_kit.block(bar + Vector3(0.05, 1.08, 0), Vector3(1.25, 0.08, 5.05), WOOD_LIGHT, MeshKit.WOOD)
	for k in 5:
		var z := -2.0 + k
		_kit.block(bar + Vector3(0.56, 0.52, z), Vector3(0.04, 0.8, 0.8), WOOD.darkened(0.15), MeshKit.WOOD)
		_kit.block(bar + Vector3(0.58, 0.52, z), Vector3(0.03, 0.6, 0.6), WOOD.lightened(0.05), MeshKit.WOOD)
	for k in 4:
		_mug(bar + Vector3(0.3 + (k % 2) * 0.15, 1.12, -1.6 + k * 0.35))
	_barrel(bar + Vector3(0.0, 1.12, 1.6), 0.24, 0.55, true)
	_kit.block(bar + Vector3(0.35, 1.2, -0.6), Vector3(0.34, 0.03, 0.26), Color(0.42, 0.2, 0.16), MeshKit.CLOTH)
	_kit.block(bar + Vector3(0.35, 1.225, -0.6), Vector3(0.3, 0.02, 0.24), PAPER, MeshKit.PLAIN)
	_kit.cylinder(Transform3D(Basis(), bar + Vector3(0.35, 1.12, 0.45)), 0.06, 0.08, 0.06, 8, BRASS, MeshKit.METAL)
	_kit.ball(bar + Vector3(0.35, 1.2, 0.45), 0.02, BRASS, MeshKit.METAL)
	# Estantes detras del mostrador con frascos y botellas.
	for k in 3:
		var y := 1.4 + k * 0.6
		_kit.block(Vector3(-h.x + 0.2, y, 0), Vector3(0.36, 0.05, 4.2), WOOD_LIGHT, MeshKit.WOOD)
		for s: float in [-1.0, 1.0]:
			_kit.box(Transform3D(Basis(Vector3.BACK, 0.7), Vector3(-h.x + 0.15, y - 0.15, s * 1.8)), Vector3(0.05, 0.35, 0.05), BEAM, MeshKit.WOOD)
		for j in 9:
			var z := -1.9 + j * 0.47 + _rng.randf_range(-0.05, 0.05)
			var col: Color = GLASS_JARS[(j + k) % GLASS_JARS.size()]
			if (j + k) % 3 == 0:
				_bottle(Vector3(-h.x + 0.22, y + 0.025, z), col.darkened(0.3))
			else:
				_jar(Vector3(-h.x + 0.22, y + 0.025, z), col)
	# Mesas con bancos, velas, jarras y platos.
	for t: Vector3 in [Vector3(-1.0, 0, 1.5), Vector3(1.6, 0, 0.0)]:
		_collide(root, t + Vector3(0, 0.4, 0), Vector3(1.4, 0.8, 1.4))
		_table(t, Vector2(1.4, 1.4))
		for s: float in [-1.0, 1.0]:
			_stool(t + Vector3(s * 1.0, 0, _rng.randf_range(-0.2, 0.2)))
		_candle(root, t + Vector3(0.0, 0.82, 0.0), false, 0.12)
		_kit.cylinder(Transform3D(Basis(), t + Vector3(0, 0.8, 0)), 0.06, 0.05, 0.02, 8, Color(0.4, 0.55, 0.45), MeshKit.PLAIN)
		_mug(t + Vector3(0.35, 0.8, 0.3))
		_plate(t + Vector3(-0.35, 0.8, -0.25))
	_mug(Vector3(1.6 - 0.4, 0.8, -0.35))
	# La chimenea en la pared del fondo, con fuego que alumbra y titila.
	_fireplace(root, Vector3(-1.8, 0, -h.z), size.y)
	# Aparador con platos junto a la puerta, percha y cuadro.
	var hutch := Vector3(-h.x + 0.35, 0, h.z - 1.2)
	_collide(root, hutch + Vector3(0, 1.0, 0), Vector3(0.6, 2.0, 1.4))
	_kit.block(hutch + Vector3(0, 0.45, 0), Vector3(0.6, 0.9, 1.4), WOOD, MeshKit.WOOD)
	_kit.block(hutch + Vector3(-0.1, 1.5, 0), Vector3(0.36, 1.2, 1.4), WOOD, MeshKit.WOOD)
	for y: float in [1.2, 1.6, 2.0]:
		_kit.block(hutch + Vector3(0.05, y, 0), Vector3(0.36, 0.03, 1.3), WOOD_LIGHT, MeshKit.WOOD)
		for k in 4:
			var plate_p := hutch + Vector3(0.08, y + 0.15, -0.45 + k * 0.3)
			_kit.cylinder(Transform3D(Basis(Vector3.BACK, PI * 0.5 - 0.2), plate_p), 0.12, 0.12, 0.02, 10, Color(0.92, 0.9, 0.84) if k % 2 == 0 else Color(0.35, 0.5, 0.7), MeshKit.PLAIN)
	_coat_rack(Vector3(h.x - 0.5, 0, h.z - 0.5))
	var east := _wall(size, "east")
	_painting(east * Transform3D(Basis(), Vector3(-2.6, 2.3, 0.02)), Vector2(1.0, 0.7), Color(0.35, 0.55, 0.65))
	# Ristras de ajos, hierbas y ollas colgando de una viga.
	for k in 5:
		var p := Vector3(-h.x + 2.7, size.y - 0.3, -1.2 + k * 0.6)
		_kit.block(p + Vector3(0, -0.2, 0), Vector3(0.015, 0.4, 0.015), Color(0.7, 0.62, 0.45), MeshKit.CLOTH)
		if k % 2 == 0:
			for i in 3:
				_kit.ball(p + Vector3(0, -0.45 - i * 0.11, 0), 0.06, Color(0.9, 0.88, 0.8), MeshKit.PLAIN)
		else:
			_kit.ball(p + Vector3(0, -0.5, 0), 0.13, Color(0.38, 0.5, 0.3), MeshKit.CLOTH)
	# Barriles apilados en un rincon.
	for p: Vector3 in [Vector3(h.x - 0.55, 0, 1.0), Vector3(h.x - 0.55, 0, 1.75)]:
		_barrel(p, 0.3, 0.8, false)
		_collide(root, p + Vector3(0, 0.4, 0), Vector3(0.65, 0.8, 0.65))
	# Ventanas: dos al frente junto a la puerta y una al este.
	var south := _wall(size, "south")
	_window(root, south, -3.2, 1.1, 1.2, 1.3, Color(0.74, 0.3, 0.26))
	_window(root, south, 3.2, 1.1, 1.2, 1.3, Color(0.74, 0.3, 0.26))
	_window(root, east, 0.8, 1.1, 1.2, 1.3, Color(0.74, 0.3, 0.26))
	_hanging_lantern(root, Vector3(0.2, size.y - 1.2, 0.6), size.y, 1.2)


func _bed(p: Vector3, quilt: Color) -> void:
	_kit.block(p + Vector3(0, 0.25, 0), Vector3(2.0, 0.22, 2.8), WOOD, MeshKit.WOOD)
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			var post_h := 1.25 if sz < 0 else 0.8
			_kit.block(p + Vector3(sx * 0.95, post_h * 0.5, sz * 1.35), Vector3(0.12, post_h, 0.12), WOOD.darkened(0.15), MeshKit.WOOD)
			_kit.ball(p + Vector3(sx * 0.95, post_h + 0.05, sz * 1.35), 0.08, WOOD.darkened(0.15), MeshKit.WOOD)
	_kit.block(p + Vector3(0, 0.85, -1.36), Vector3(1.8, 0.7, 0.07), WOOD.darkened(0.08), MeshKit.WOOD)
	_kit.block(p + Vector3(0, 0.55, 1.36), Vector3(1.8, 0.35, 0.06), WOOD.darkened(0.08), MeshKit.WOOD)
	_kit.block(p + Vector3(0, 0.44, 0), Vector3(1.8, 0.18, 2.6), Color(0.92, 0.9, 0.84), MeshKit.CLOTH)
	# Colcha de retazos.
	for i in 4:
		for j in 5:
			var c := quilt if (i + j) % 2 == 0 else Color(0.88, 0.78, 0.55)
			if (i * 5 + j) % 7 == 3:
				c = Color(0.72, 0.32, 0.28)
			_kit.block(p + Vector3(-0.72 + i * 0.48, 0.56, -0.2 + j * 0.34), Vector3(0.47, 0.06, 0.33), c, MeshKit.CLOTH)
	_kit.block(p + Vector3(0, 0.5, 1.5 - 0.15), Vector3(1.95, 0.2, 0.08), quilt.darkened(0.15), MeshKit.CLOTH)
	for s: float in [-0.45, 0.45]:
		_kit.box(Transform3D(Basis(Vector3.RIGHT, 0.2), p + Vector3(s, 0.66, -1.02)), Vector3(0.75, 0.18, 0.42), Color(0.96, 0.95, 0.9), MeshKit.CLOTH)
	_kit.block(p + Vector3(0, 0.62, 1.0), Vector3(1.7, 0.1, 0.45), Color(0.7, 0.55, 0.35), MeshKit.CLOTH)


func _fireplace(root: Node3D, p: Vector3, ceiling: float) -> void:
	var fx := Transform3D(Basis(), p)
	_collide(root, p + Vector3(0, 0.9, 0.35), Vector3(2.4, 1.8, 0.7))
	# Piedra del frente, boca oscura y campana hasta el techo.
	for s: float in [-1.0, 1.0]:
		_kit.box(fx * Transform3D(Basis(), Vector3(s * 0.95, 0.75, 0.35)), Vector3(0.5, 1.5, 0.7), STONE, MeshKit.MASONRY)
	_kit.box(fx * Transform3D(Basis(), Vector3(0, 1.35, 0.35)), Vector3(2.4, 0.4, 0.7), STONE, MeshKit.MASONRY)
	_kit.box(fx * Transform3D(Basis(), Vector3(0, 0.6, 0.1)), Vector3(1.4, 1.2, 0.2), Color(0.08, 0.07, 0.07))
	_kit.box(fx * Transform3D(Basis(), Vector3(0, 0.6, 0.38)), Vector3(0.05, 1.2, 0.5), Color(0.12, 0.1, 0.1))
	_kit.box(fx * Transform3D(Basis(), Vector3(0, 0.03, 0.55)), Vector3(2.6, 0.06, 1.2), STONE.darkened(0.15), MeshKit.MASONRY)
	_kit.box(fx * Transform3D(Basis(), Vector3(0, 1.6, 0.45)), Vector3(2.7, 0.12, 0.9), WOOD, MeshKit.WOOD)
	_kit.box(fx * Transform3D(Basis(), Vector3(0, (1.66 + ceiling) * 0.5, 0.3)), Vector3(1.9, ceiling - 1.66, 0.6), STONE.lightened(0.05), MeshKit.MASONRY)
	# Lenos, reja y ollas.
	for k in 3:
		var yaw := -0.4 + k * 0.4
		_kit.cylinder(Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3.BACK, PI * 0.5), p + Vector3(-0.35 + k * 0.05, 0.12, 0.35 + k * 0.06)), 0.07, 0.07, 0.7, 6, Color(0.3, 0.2, 0.13), MeshKit.WOOD)
	_kit.block(p + Vector3(0, 0.05, 0.38), Vector3(0.9, 0.04, 0.4), IRON, MeshKit.METAL)
	_kit.cylinder(Transform3D(Basis(), p + Vector3(0.75, 0.06, 0.95)), 0.16, 0.2, 0.3, 10, IRON, MeshKit.METAL, true)
	_kit.cylinder(Transform3D(Basis(), p + Vector3(-0.85, 0.06, 0.9)), 0.12, 0.12, 0.5, 8, Color(0.55, 0.42, 0.28), MeshKit.WOOD, true)
	# Sobre la repisa: un reloj, un jarron y dos velas.
	_kit.block(p + Vector3(0, 1.88, 0.45), Vector3(0.3, 0.44, 0.18), WOOD.darkened(0.1), MeshKit.WOOD)
	_kit.cylinder(Transform3D(Basis(Vector3.RIGHT, PI * 0.5), p + Vector3(0, 1.95, 0.54)), 0.11, 0.11, 0.01, 12, PAPER)
	_kit.cylinder(Transform3D(Basis(), p + Vector3(0.75, 1.66, 0.45)), 0.08, 0.12, 0.3, 8, Color(0.3, 0.45, 0.62), MeshKit.PLAIN, true)
	for s: float in [-1.0, 1.0]:
		_candle(root, p + Vector3(s * 1.1, 1.66, 0.45), false, 0.2)
	# El fuego y su luz.
	var fire := FireFX.hearth(0.9)
	fire.position = p + Vector3(0, 0.12, 0.35)
	root.add_child(fire)
	var light := OmniLight3D.new()
	light.name = "FireLight"
	light.position = p + Vector3(0, 0.7, 0.9)
	light.light_color = Color(1.0, 0.6, 0.3)
	light.light_energy = 2.4
	light.omni_range = 8.0
	light.omni_attenuation = 1.3
	light.shadow_enabled = true
	root.add_child(light)
	room_lights[room_lights.keys().back()].flicker.append([light, 2.4])


# --- el taller de Elias ---------------------------------------------------------------

func _furnish_taller(root: Node3D, size: Vector3) -> void:
	var h := size * 0.5
	# El escritorio de Elias con la libreta.
	var desk := Vector3(0, 0, -h.z + 1.2)
	_collide(root, desk + Vector3(0, 0.45, 0), Vector3(3.0, 0.9, 1.3))
	_desk(desk, Vector2(3.0, 1.3))
	var it := _interact(root, desk + Vector3(0, 0.9, 1.2), "Leer la libreta de Elías")
	it.interacted.connect(func(_by: Player) -> void: notebook_read.emit())
	# La libreta de cuero, papeles, tintero y pluma, lupa y una lampara.
	_kit.block(desk + Vector3(-0.3, 0.93, 0.1), Vector3(0.5, 0.06, 0.38), Color(0.35, 0.22, 0.16), MeshKit.CLOTH)
	_kit.block(desk + Vector3(-0.3, 0.965, 0.1), Vector3(0.46, 0.01, 0.34), PAPER, MeshKit.PLAIN)
	_kit.block(desk + Vector3(-0.08, 0.95, 0.1), Vector3(0.03, 0.08, 0.38), Color(0.6, 0.18, 0.15), MeshKit.CLOTH)
	for k in 4:
		var c := PAPER.darkened(_rng.randf() * 0.1)
		_kit.box(Transform3D(Basis(Vector3.UP, _rng.randf_range(-0.4, 0.4)), desk + Vector3(0.55 + k * 0.06, 0.91 + k * 0.004, -0.05 + k * 0.03)), Vector3(0.5, 0.004, 0.36), c, MeshKit.PLAIN)
	_kit.cylinder(Transform3D(Basis(), desk + Vector3(1.1, 0.9, 0.35)), 0.05, 0.045, 0.07, 8, Color(0.1, 0.1, 0.14), MeshKit.PLAIN, true)
	_kit.box(Transform3D(Basis(Vector3.BACK, 0.5), desk + Vector3(1.15, 1.02, 0.35)), Vector3(0.015, 0.26, 0.04), Color(0.95, 0.95, 0.92), MeshKit.CLOTH)
	_kit.ring(Transform3D(Basis(), desk + Vector3(0.2, 0.92, 0.35)), 0.06, 0.015, 12, BRASS, MeshKit.METAL)
	_kit.box(Transform3D(Basis(Vector3.UP, 0.6), desk + Vector3(0.28, 0.915, 0.44)), Vector3(0.02, 0.02, 0.14), WOOD, MeshKit.WOOD)
	_oil_lamp(root, desk + Vector3(-1.15, 0.9, -0.3))
	# Silla frente al escritorio.
	_chair(desk + Vector3(0.75, 0, 1.0), PI)
	# El mapa en blanco clavado en la pared, con bocetos y tachuelas alrededor.
	var north := _wall(size, "north")
	_kit.box(north * Transform3D(Basis(), Vector3(0, 2.3, 0.02)), Vector3(3.8, 2.0, 0.03), WOOD, MeshKit.WOOD)
	_kit.box(north * Transform3D(Basis(), Vector3(0, 2.3, 0.04)), Vector3(3.6, 1.8, 0.02), PAPER, MeshKit.PLAIN)
	for sx: float in [-1.0, 1.0]:
		for sy: float in [-1.0, 1.0]:
			_kit.ball(north * Vector3(sx * 1.7, 2.3 + sy * 0.82, 0.06), 0.025, Color(0.75, 0.2, 0.18), MeshKit.METAL)
	# Una rosa de los vientos dibujada en una esquina del mapa y una linea de costa apenas empezada.
	for k in 4:
		_kit.box(north * Transform3D(Basis(Vector3.BACK, PI * 0.25 * k), Vector3(1.35, 1.75, 0.055)), Vector3(0.012, 0.3, 0.004), Color(0.3, 0.25, 0.2), MeshKit.PLAIN)
	var prev := Vector3(-1.2, 2.5, 0.055)
	for k in 6:
		var nxt := Vector3(-1.2 + (k + 1) * 0.16, 2.5 + sin(k * 1.3) * 0.12, 0.055)
		var d := nxt - prev
		_kit.box(north * Transform3D(Basis(Vector3.BACK, atan2(d.y, d.x)), (prev + nxt) * 0.5), Vector3(d.length(), 0.012, 0.004), Color(0.3, 0.25, 0.2), MeshKit.PLAIN)
		prev = nxt
	for k in 5:
		var u := -2.9 + (k % 2) * 0.55 if k < 2 else 2.4 + (k % 2) * 0.5
		var v := 2.7 - (k % 3) * 0.55
		_kit.box(north * Transform3D(Basis(Vector3.BACK, _rng.randf_range(-0.15, 0.15)), Vector3(u, v, 0.03)), Vector3(0.42, 0.32, 0.01), PAPER.darkened(0.08), MeshKit.PLAIN)
	# Biblioteca en la pared este: libros y rollos de mapas.
	var shelf := Vector3(h.x - 0.6, 0, 0)
	_collide(root, shelf + Vector3(0, 1.2, 0), Vector3(0.9, 2.4, 4.5))
	_bookcase(shelf, Vector3(0.9, 2.4, 4.5))
	# Mesa de dibujo con el tablero inclinado, reglas, compas y rollos.
	var table := Vector3(-h.x + 1.5, 0, 1.0)
	_collide(root, table + Vector3(0, 0.45, 0), Vector3(2.0, 0.9, 1.4))
	_table(table, Vector2(2.0, 1.4), 0.9)
	var board := Transform3D(Basis(Vector3.BACK, -0.35) * Basis(Vector3.UP, PI * 0.5), table + Vector3(0.1, 1.08, 0))
	_kit.box(board, Vector3(1.2, 0.04, 0.9), WOOD_LIGHT, MeshKit.WOOD)
	_kit.box(board.translated_local(Vector3(0, 0.025, 0)), Vector3(1.0, 0.01, 0.7), PAPER, MeshKit.PLAIN)
	_kit.box(board.translated_local(Vector3(0.1, 0.04, 0.1)), Vector3(0.7, 0.01, 0.05), WOOD, MeshKit.WOOD)
	for s: float in [-1.0, 1.0]:
		_kit.box(Transform3D(Basis(Vector3.BACK, s * 0.25), table + Vector3(-0.5 + s * 0.03, 1.0, -0.45)), Vector3(0.012, 0.18, 0.012), BRASS, MeshKit.METAL)
	for k in 3:
		_kit.cylinder(Transform3D(Basis(Vector3.RIGHT, PI * 0.5), table + Vector3(-0.6 + k * 0.12, 0.96, -0.3)), 0.045, 0.045, 0.7, 8, PAPER.darkened(0.05 * k), MeshKit.PLAIN)
	_stool(table + Vector3(1.25, 0, 0.2))
	# Globo terraqueo sobre un pie, en la esquina.
	var globe := Vector3(-h.x + 0.8, 0, -h.z + 0.8)
	_kit.cylinder(Transform3D(Basis(), globe), 0.3, 0.32, 0.05, 10, WOOD, MeshKit.WOOD)
	_kit.cylinder(Transform3D(Basis(), globe + Vector3(0, 0.05, 0)), 0.04, 0.04, 0.7, 6, WOOD, MeshKit.WOOD)
	_kit.ring(Transform3D(Basis(Vector3.RIGHT, PI * 0.5 - 0.4), globe + Vector3(0, 1.05, 0)), 0.38, 0.03, 18, BRASS, MeshKit.METAL)
	var sphere := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.34
	sm.height = 0.68
	sphere.mesh = sm
	sphere.material_override = _globe_material()
	sphere.position = globe + Vector3(0, 1.05, 0)
	sphere.rotation = Vector3(0.4, 0.8, 0)
	root.add_child(sphere)
	# Catalejo en su tripode junto a la ventana, cofre y pila de libros.
	var scope := Vector3(-h.x + 0.9, 0, -1.6)
	for k in 3:
		var a := TAU * k / 3.0
		_kit.box(Transform3D(Basis(Vector3.UP, a) * Basis(Vector3.RIGHT, 0.3), scope + Vector3(cos(a) * 0.15, 0.6, sin(a) * 0.15)), Vector3(0.03, 1.25, 0.03), WOOD, MeshKit.WOOD)
	_kit.cylinder(Transform3D(Basis(Vector3.BACK, PI * 0.5 + 0.2) * Basis(Vector3.UP, 0.0), scope + Vector3(0.45, 1.2, 0)), 0.05, 0.035, 0.95, 10, BRASS, MeshKit.METAL, true)
	var chest := Vector3(h.x - 1.5, 0, h.z - 0.6)
	_collide(root, chest + Vector3(0, 0.3, 0), Vector3(1.1, 0.6, 0.6))
	_kit.block(chest + Vector3(0, 0.27, 0), Vector3(1.1, 0.54, 0.6), WOOD.darkened(0.1), MeshKit.WOOD)
	_kit.cylinder(Transform3D(Basis(Vector3.BACK, PI * 0.5), chest + Vector3(0.55, 0.54, 0)), 0.3, 0.3, 1.1, 10, WOOD.darkened(0.1), MeshKit.WOOD, false, true)
	for s: float in [-1.0, 1.0]:
		_kit.block(chest + Vector3(s * 0.35, 0.45, 0), Vector3(0.06, 0.92, 0.64), IRON, MeshKit.METAL)
	_kit.block(chest + Vector3(0, 0.45, 0.31), Vector3(0.1, 0.12, 0.02), BRASS, MeshKit.METAL)
	for k in 5:
		_kit.box(Transform3D(Basis(Vector3.UP, _rng.randf_range(-0.3, 0.3)), Vector3(h.x - 1.5, 0.05 + k * 0.08, -h.z + 0.6)), Vector3(0.45, 0.08, 0.32), BOOKS[k % BOOKS.size()], MeshKit.CLOTH)
	_rug(Vector3(0, 0, 0.3), Vector2(3.0, 2.0), Color(0.3, 0.38, 0.5), Color(0.85, 0.75, 0.5))
	# Ventanas: oeste (junto al catalejo) y dos al frente.
	var west := _wall(size, "west")
	var south := _wall(size, "south")
	_window(root, west, 1.6, 1.1, 1.1, 1.3, Color(0.3, 0.42, 0.55))
	_window(root, south, -2.8, 1.1, 1.1, 1.3, Color(0.3, 0.42, 0.55))
	_window(root, south, 2.8, 1.1, 1.1, 1.3, Color(0.3, 0.42, 0.55))
	_hanging_lantern(root, Vector3(0, size.y - 1.1, -0.6), size.y, 1.1)


# --- el faro de Ulises ----------------------------------------------------------------

func _furnish_faro(root: Node3D, size: Vector3) -> void:
	var h := size * 0.5
	# Escalera de caracol: escalones en cuña alrededor del poste, con baranda.
	var axis := Vector3(h.x - 1.6, 0, -h.z + 1.6)
	_collide(root, axis + Vector3(0, size.y * 0.5, 0), Vector3(0.4, size.y, 0.4))
	_kit.cylinder(Transform3D(Basis(), axis), 0.18, 0.16, size.y, 10, WOOD.darkened(0.1), MeshKit.WOOD, true)
	var steps := 14
	for k in steps:
		var a := TAU * 1.1 * k / steps
		var y := 0.25 + k * (size.y - 0.4) / steps
		var b := Basis(Vector3.UP, -a)
		_kit.box(Transform3D(b, axis + b * Vector3(0.55, y, 0)), Vector3(0.95, 0.07, 0.42), WOOD_LIGHT.darkened(_rng.randf() * 0.1), MeshKit.WOOD)
		_kit.box(Transform3D(b, axis + b * Vector3(0.98, y + 0.45, 0)), Vector3(0.03, 0.9, 0.03), IRON, MeshKit.METAL)
		if k > 0:
			var a0 := TAU * 1.1 * (k - 1) / steps
			var y0 := 0.25 + (k - 1) * (size.y - 0.4) / steps
			var p0 := axis + Basis(Vector3.UP, -a0) * Vector3(0.98, y0 + 0.9, 0)
			var p1 := axis + b * Vector3(0.98, y + 0.9, 0)
			_segment(p0, p1, 0.04, IRON, MeshKit.METAL)
	_kit.block(Vector3(axis.x + 0.3, size.y - 0.02, axis.z + 0.3), Vector3(1.2, 0.06, 1.2), Color(0.06, 0.05, 0.05))
	var it := _interact(root, Vector3(h.x - 2.8, 1.0, -h.z + 2.4), "Subir a la linterna")
	it.interacted.connect(func(_by: Player) -> void: travel("", gallery_point))
	# El escritorio de Ulises: bitacora, sextante, carta nautica y lampara.
	var desk := Vector3(-h.x + 1.0, 0, -1.0)
	_collide(root, desk + Vector3(0, 0.45, 0), Vector3(1.4, 0.9, 2.4))
	_desk(desk, Vector2(1.4, 2.4))
	_kit.block(desk + Vector3(0.05, 0.915, -0.4), Vector3(0.9, 0.006, 0.8), Color(0.88, 0.84, 0.7), MeshKit.PLAIN)
	for k in 3:
		_kit.box(Transform3D(Basis(Vector3.UP, 0.3 * k), desk + Vector3(0.05 + k * 0.1, 0.92, -0.4 + k * 0.1)), Vector3(0.3, 0.004, 0.006), Color(0.3, 0.3, 0.45), MeshKit.PLAIN)
	_kit.block(desk + Vector3(0.1, 0.94, 0.45), Vector3(0.42, 0.06, 0.55), Color(0.2, 0.28, 0.38), MeshKit.CLOTH)
	_kit.block(desk + Vector3(0.1, 0.975, 0.45), Vector3(0.38, 0.01, 0.5), PAPER, MeshKit.PLAIN)
	var sext := desk + Vector3(-0.25, 0.93, 0.6)
	for k in 3:
		_kit.box(Transform3D(Basis(Vector3.UP, -0.5 + k * 0.5), sext), Vector3(0.02, 0.02, 0.3), BRASS, MeshKit.METAL)
	_kit.ring(Transform3D(Basis(), sext + Vector3(0, 0.01, 0.1)), 0.14, 0.02, 10, BRASS, MeshKit.METAL)
	_oil_lamp(root, desk + Vector3(-0.35, 0.9, -1.0))
	_chair(desk + Vector3(1.0, 0, 0.0), -PI * 0.5)
	# Catre con manta y almohada.
	var cot := Vector3(-h.x + 1.0, 0, 2.0)
	_collide(root, cot + Vector3(0, 0.3, 0), Vector3(1.6, 0.6, 2.2))
	_kit.block(cot + Vector3(0, 0.35, 0), Vector3(1.0, 0.1, 2.1), WOOD, MeshKit.WOOD)
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			_kit.block(cot + Vector3(sx * 0.45, 0.17, sz * 0.98), Vector3(0.08, 0.34, 0.08), WOOD.darkened(0.1), MeshKit.WOOD)
	_kit.block(cot + Vector3(0, 0.46, 0), Vector3(0.95, 0.12, 2.0), Color(0.88, 0.86, 0.8), MeshKit.CLOTH)
	_kit.block(cot + Vector3(0, 0.55, 0.3), Vector3(1.05, 0.07, 1.4), Color(0.36, 0.42, 0.5), MeshKit.CLOTH)
	for k in 3:
		_kit.block(cot + Vector3(0, 0.59, -0.1 + k * 0.4), Vector3(1.06, 0.01, 0.06), Color(0.8, 0.75, 0.6), MeshKit.CLOTH)
	_kit.box(Transform3D(Basis(Vector3.RIGHT, 0.2), cot + Vector3(0, 0.6, -0.8)), Vector3(0.7, 0.16, 0.38), Color(0.95, 0.94, 0.9), MeshKit.CLOTH)
	# Barriles de aceite para la linterna, cajon del lente de repuesto y soga.
	for p: Vector3 in [Vector3(1.0, 0, h.z - 0.6), Vector3(1.7, 0, h.z - 0.6), Vector3(1.35, 0.8, h.z - 0.62)]:
		_barrel(p, 0.3, 0.8, false)
	_collide(root, Vector3(1.35, 0.8, h.z - 0.6), Vector3(1.4, 1.6, 0.7))
	var crate := Vector3(h.x - 1.2, 0, 1.2)
	_collide(root, crate + Vector3(0, 0.35, 0), Vector3(0.8, 0.7, 0.8))
	_kit.block(crate + Vector3(0, 0.35, 0), Vector3(0.8, 0.7, 0.8), WOOD_LIGHT, MeshKit.WOOD)
	for s: float in [-1.0, 1.0]:
		_kit.block(crate + Vector3(0, 0.35, s * 0.41), Vector3(0.82, 0.08, 0.02), WOOD, MeshKit.WOOD)
		_kit.block(crate + Vector3(s * 0.41, 0.35, 0), Vector3(0.02, 0.08, 0.82), WOOD, MeshKit.WOOD)
	_kit.ball(crate + Vector3(0, 0.85, 0), 0.22, Color(0.75, 0.85, 0.9), MeshKit.METAL)
	for k in 4:
		_kit.ring(Transform3D(Basis(), Vector3(-1.0, 0.04 + k * 0.07, h.z - 0.7)), 0.32 - k * 0.02, 0.07, 12, Color(0.72, 0.62, 0.44), MeshKit.CLOTH)
	# En las paredes: salvavidas, timon, barometro y una carta enmarcada.
	var west := _wall(size, "west")
	var east := _wall(size, "east")
	var north := _wall(size, "north")
	_kit.ring(east * Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(1.1, 2.3, 0.08)), 0.32, 0.11, 16, Color(0.75, 0.22, 0.2), MeshKit.CLOTH, Color(0.95, 0.94, 0.9))
	var wheel := north * Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(-0.6, 2.4, 0.1))
	_kit.ring(wheel, 0.45, 0.06, 18, WOOD, MeshKit.WOOD)
	_kit.cylinder(wheel.translated_local(Vector3(0, -0.05, 0)), 0.1, 0.1, 0.1, 8, WOOD.darkened(0.1), MeshKit.WOOD)
	for k in 8:
		var b := Basis(Vector3.UP, TAU * k / 8.0)
		_kit.box(wheel * Transform3D(b, b * Vector3(0.38, 0, 0)), Vector3(0.75, 0.04, 0.04), WOOD, MeshKit.WOOD)
		_kit.box(wheel * Transform3D(b, b * Vector3(0.6, 0, 0)), Vector3(0.18, 0.05, 0.05), WOOD.darkened(0.1), MeshKit.WOOD)
	_kit.cylinder(west * Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(-0.8, 2.2, 0.02)), 0.16, 0.16, 0.06, 14, BRASS, MeshKit.METAL)
	_kit.cylinder(west * Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(-0.8, 2.2, 0.08)), 0.13, 0.13, 0.005, 14, PAPER)
	_painting(west * Transform3D(Basis(), Vector3(0.9, 2.3, 0.02)), Vector2(0.9, 0.65), Color(0.78, 0.72, 0.55))
	_rug(Vector3(0.2, 0, 0.6), Vector2(1.6, 2.2), Color(0.28, 0.34, 0.48), Color(0.8, 0.72, 0.5))
	# Ventanas: al frente y al este.
	var south := _wall(size, "south")
	_window(root, south, 2.0, 1.2, 0.8, 1.2, Color(0.35, 0.45, 0.58))
	_window(root, east, -1.3, 1.5, 0.8, 1.2, Color(0.35, 0.45, 0.58))
	_hanging_lantern(root, Vector3(-0.4, size.y - 1.3, 0.4), size.y, 1.1)


# --- muebles y objetos ----------------------------------------------------------------

func _table(p: Vector3, top: Vector2, height: float = 0.8) -> void:
	_kit.block(p + Vector3(0, height - 0.03, 0), Vector3(top.x, 0.06, top.y), WOOD_LIGHT, MeshKit.WOOD)
	_kit.block(p + Vector3(0, height - 0.12, 0), Vector3(top.x - 0.16, 0.12, top.y - 0.16), WOOD, MeshKit.WOOD)
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			_kit.block(p + Vector3(sx * (top.x * 0.5 - 0.1), (height - 0.06) * 0.5, sz * (top.y * 0.5 - 0.1)), Vector3(0.08, height - 0.06, 0.08), WOOD, MeshKit.WOOD)


func _desk(p: Vector3, top: Vector2) -> void:
	_kit.block(p + Vector3(0, 0.87, 0), Vector3(top.x, 0.06, top.y), WOOD_LIGHT, MeshKit.WOOD)
	for s: float in [-1.0, 1.0]:
		# Cajoneras a los lados.
		var side := Vector3(s * (top.x * 0.5 - 0.3), 0.42, 0)
		if top.x < top.y:
			side = Vector3(0, 0.42, s * (top.y * 0.5 - 0.3))
		var dims := Vector3(0.55, 0.84, top.y - 0.06) if top.x >= top.y else Vector3(top.x - 0.06, 0.84, 0.55)
		_kit.block(p + side, dims, WOOD, MeshKit.WOOD)
		for k in 3:
			var front := Vector3(0, 0.18 + k * 0.26 - 0.42, (dims.z * 0.5 + 0.01)) if top.x >= top.y else Vector3(dims.x * 0.5 + 0.01, 0.18 + k * 0.26 - 0.42, 0)
			var dsize := Vector3(0.48, 0.22, 0.02) if top.x >= top.y else Vector3(0.02, 0.22, 0.48)
			_kit.block(p + side + front, dsize, WOOD.darkened(0.1), MeshKit.WOOD)
			_kit.ball(p + side + front * 1.04, 0.025, BRASS, MeshKit.METAL)


func _chair(p: Vector3, yaw: float) -> void:
	var xf := Transform3D(Basis(Vector3.UP, yaw), p)
	_kit.box(xf.translated_local(Vector3(0, 0.47, 0)), Vector3(0.46, 0.05, 0.44), WOOD_LIGHT, MeshKit.WOOD)
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			_kit.box(xf.translated_local(Vector3(sx * 0.19, 0.23, sz * 0.18)), Vector3(0.05, 0.46, 0.05), WOOD, MeshKit.WOOD)
		_kit.box(xf.translated_local(Vector3(sx * 0.19, 0.75, -0.2)), Vector3(0.05, 0.56, 0.05), WOOD, MeshKit.WOOD)
	for y: float in [0.72, 0.92]:
		_kit.box(xf.translated_local(Vector3(0, y, -0.2)), Vector3(0.42, 0.07, 0.03), WOOD, MeshKit.WOOD)


func _stool(p: Vector3) -> void:
	_kit.cylinder(Transform3D(Basis(), p + Vector3(0, 0.44, 0)), 0.2, 0.2, 0.05, 10, WOOD_LIGHT, MeshKit.WOOD)
	for k in 3:
		var a := TAU * k / 3.0
		_kit.box(Transform3D(Basis(Vector3.UP, a) * Basis(Vector3.RIGHT, 0.12), p + Vector3(cos(a) * 0.12, 0.22, sin(a) * 0.12)), Vector3(0.04, 0.46, 0.04), WOOD, MeshKit.WOOD)


func _bookcase(p: Vector3, dims: Vector3) -> void:
	var back_x := p.x + dims.x * 0.5 - 0.05
	_kit.block(Vector3(back_x, dims.y * 0.5, p.z), Vector3(0.06, dims.y, dims.z), WOOD.darkened(0.15), MeshKit.WOOD)
	for s: float in [-1.0, 1.0]:
		_kit.block(Vector3(p.x, dims.y * 0.5, p.z + s * (dims.z * 0.5 - 0.03)), Vector3(dims.x, dims.y, 0.06), WOOD, MeshKit.WOOD)
	var shelves := 5
	for k in shelves + 1:
		var y := 0.05 + k * (dims.y - 0.1) / shelves
		_kit.block(Vector3(p.x, y, p.z), Vector3(dims.x, 0.05, dims.z - 0.08), WOOD, MeshKit.WOOD)
		if k == shelves:
			break
		# Libros de alturas y colores distintos; en algunos estantes, rollos de mapas.
		var z := p.z - dims.z * 0.5 + 0.1
		var shelf_h := (dims.y - 0.1) / shelves
		if k % 2 == 1:
			while z < p.z + dims.z * 0.5 - 0.2:
				var r := _rng.randf_range(0.05, 0.08)
				_kit.cylinder(Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(p.x + dims.x * 0.5 - 0.1, y + 0.03 + r, z + r)), r, r, dims.x - 0.15, 8, PAPER.darkened(_rng.randf() * 0.15), MeshKit.PLAIN)
				z += r * 2.0 + 0.02
		else:
			while z < p.z + dims.z * 0.5 - 0.15:
				var t := _rng.randf_range(0.04, 0.09)
				var bh := _rng.randf_range(0.6, 0.9) * shelf_h
				var lean := 0.0 if _rng.randf() > 0.1 else 0.2
				_kit.box(Transform3D(Basis(Vector3.RIGHT, lean), Vector3(p.x + 0.05, y + 0.025 + bh * 0.5, z + t * 0.5)), Vector3(dims.x * 0.75, bh, t), BOOKS[_rng.randi() % BOOKS.size()].darkened(_rng.randf() * 0.15), MeshKit.CLOTH)
				z += t + 0.005 + (0.15 if lean > 0.0 else 0.0)


func _rug(p: Vector3, dims: Vector2, color: Color, border: Color) -> void:
	_kit.block(p + Vector3(0, 0.012, 0), Vector3(dims.x, 0.02, dims.y), border, MeshKit.CLOTH)
	_kit.block(p + Vector3(0, 0.016, 0), Vector3(dims.x - 0.2, 0.02, dims.y - 0.2), color, MeshKit.CLOTH)
	_kit.block(p + Vector3(0, 0.02, 0), Vector3(dims.x * 0.35, 0.02, dims.y * 0.35), border.darkened(0.1), MeshKit.CLOTH)
	for s: float in [-1.0, 1.0]:
		for k in int(dims.x / 0.1):
			_kit.block(p + Vector3(-dims.x * 0.5 + 0.05 + k * 0.1, 0.008, s * (dims.y * 0.5 + 0.05)), Vector3(0.02, 0.01, 0.1), border, MeshKit.CLOTH)


func _mug(p: Vector3) -> void:
	_kit.cylinder(Transform3D(Basis(), p), 0.05, 0.055, 0.13, 8, Color(0.55, 0.38, 0.22), MeshKit.WOOD, true)
	_kit.block(p + Vector3(0.065, 0.07, 0), Vector3(0.025, 0.08, 0.02), Color(0.55, 0.38, 0.22), MeshKit.WOOD)
	_kit.cylinder(Transform3D(Basis(), p + Vector3(0, 0.12, 0)), 0.048, 0.048, 0.015, 8, Color(0.95, 0.92, 0.82), MeshKit.PLAIN)


func _plate(p: Vector3) -> void:
	_kit.cylinder(Transform3D(Basis(), p), 0.14, 0.16, 0.02, 12, Color(0.92, 0.9, 0.84), MeshKit.PLAIN)
	_kit.ball(p + Vector3(0.03, 0.04, 0), 0.045, Color(0.75, 0.55, 0.3), MeshKit.PLAIN)
	_kit.ball(p + Vector3(-0.04, 0.03, 0.03), 0.035, Color(0.5, 0.7, 0.35), MeshKit.PLAIN)


func _jar(p: Vector3, color: Color) -> void:
	_kit.cylinder(Transform3D(Basis(), p), 0.07, 0.07, 0.2, 8, color, MeshKit.PLAIN, true)
	_kit.cylinder(Transform3D(Basis(), p + Vector3(0, 0.2, 0)), 0.075, 0.075, 0.04, 8, Color(0.6, 0.48, 0.3), MeshKit.WOOD)


func _bottle(p: Vector3, color: Color) -> void:
	_kit.cylinder(Transform3D(Basis(), p), 0.05, 0.05, 0.2, 8, color, MeshKit.METAL, true)
	_kit.cylinder(Transform3D(Basis(), p + Vector3(0, 0.2, 0)), 0.05, 0.018, 0.08, 8, color, MeshKit.METAL, true)
	_kit.cylinder(Transform3D(Basis(), p + Vector3(0, 0.28, 0)), 0.02, 0.02, 0.04, 6, Color(0.6, 0.45, 0.3), MeshKit.WOOD)


func _barrel(p: Vector3, r: float, height: float, tap: bool) -> void:
	var xf := Transform3D(Basis(Vector3.UP, _rng.randf() * TAU), p)
	var wood := Color(0.5, 0.34, 0.2).darkened(_rng.randf() * 0.15)
	if tap:
		xf = Transform3D(Basis(Vector3.BACK, PI * 0.5), p + Vector3(height * 0.5, r + 0.08, 0))
		for s: float in [-1.0, 1.0]:
			_kit.block(p + Vector3(s * height * 0.3, 0.05, 0), Vector3(0.08, 0.1, r * 1.6), WOOD, MeshKit.WOOD)
	_kit.cylinder(xf, r, r * 1.12, height * 0.5, 10, wood, MeshKit.WOOD, true, false)
	_kit.cylinder(xf.translated_local(Vector3(0, height * 0.5, 0)), r * 1.12, r, height * 0.5, 10, wood, MeshKit.WOOD, true, true)
	_kit.cylinder(xf, r, r, 0.01, 10, wood, MeshKit.WOOD)
	for y: float in [0.12, 0.5, 0.88]:
		var rr := r * (1.12 if y == 0.5 else 1.03) + 0.005
		_kit.cylinder(xf.translated_local(Vector3(0, height * y - 0.02, 0)), rr, rr, 0.04, 10, IRON, MeshKit.METAL, true, false)
	if tap:
		_kit.block(xf * Vector3(0, -0.02, 0) + Vector3(0, -0.02, 0), Vector3(0.04, 0.04, 0.04), BRASS, MeshKit.METAL)
		_kit.block(p + Vector3(-0.02, r + 0.08, r * 0.0) + Vector3(0, -0.05, 0), Vector3(0.03, 0.08, 0.03), BRASS, MeshKit.METAL)


func _coat_rack(p: Vector3) -> void:
	_kit.cylinder(Transform3D(Basis(), p), 0.2, 0.22, 0.05, 8, WOOD, MeshKit.WOOD)
	_kit.cylinder(Transform3D(Basis(), p + Vector3(0, 0.05, 0)), 0.03, 0.03, 1.75, 6, WOOD, MeshKit.WOOD)
	for k in 4:
		var a := TAU * k / 4.0 + 0.4
		_kit.box(Transform3D(Basis(Vector3.UP, a) * Basis(Vector3.RIGHT, -0.6), p + Vector3(cos(a) * 0.1, 1.65, sin(a) * 0.1)), Vector3(0.025, 0.025, 0.25), WOOD, MeshKit.WOOD)
	# Un abrigo y un sombrero colgados.
	_kit.box(Transform3D(Basis(Vector3.UP, 0.4), p + Vector3(0.12, 1.15, 0.05)), Vector3(0.36, 0.9, 0.14), Color(0.35, 0.3, 0.25), MeshKit.CLOTH)
	_kit.cylinder(Transform3D(Basis(), p + Vector3(-0.1, 1.72, 0)), 0.2, 0.2, 0.02, 10, Color(0.3, 0.22, 0.15), MeshKit.CLOTH)
	_kit.cylinder(Transform3D(Basis(), p + Vector3(-0.1, 1.74, 0)), 0.11, 0.1, 0.12, 10, Color(0.3, 0.22, 0.15), MeshKit.CLOTH, true)


func _painting(xf: Transform3D, dims: Vector2, tone: Color) -> void:
	_kit.box(xf, Vector3(dims.x + 0.12, dims.y + 0.12, 0.04), Color(0.55, 0.42, 0.2), MeshKit.WOOD)
	_kit.box(xf.translated_local(Vector3(0, 0, 0.025)), Vector3(dims.x, dims.y, 0.01), tone, MeshKit.PLAIN)
	# Un paisaje simple: cielo, mar, una colina.
	_kit.box(xf.translated_local(Vector3(0, -dims.y * 0.2, 0.032)), Vector3(dims.x, dims.y * 0.2, 0.004), tone.darkened(0.35), MeshKit.PLAIN)
	_kit.box(xf * Transform3D(Basis(Vector3.BACK, 0.35), Vector3(-dims.x * 0.2, -dims.y * 0.28, 0.035)), Vector3(dims.x * 0.45, dims.y * 0.22, 0.004), Color(0.35, 0.5, 0.3), MeshKit.PLAIN)
	_kit.ball(xf * Vector3(dims.x * 0.28, dims.y * 0.25, 0.034), dims.y * 0.08, Color(0.98, 0.88, 0.55), MeshKit.PLAIN)


## Lampara de aceite de bronce con tubo de vidrio y luz que titila.
func _oil_lamp(root: Node3D, p: Vector3) -> void:
	_kit.cylinder(Transform3D(Basis(), p), 0.09, 0.07, 0.04, 10, BRASS, MeshKit.METAL, true)
	_kit.cylinder(Transform3D(Basis(), p + Vector3(0, 0.04, 0)), 0.03, 0.08, 0.1, 10, BRASS, MeshKit.METAL, true)
	_flames.cylinder(Transform3D(Basis(), p + Vector3(0, 0.14, 0)), 0.045, 0.035, 0.18, 8, Color.WHITE)
	_kit.ring(Transform3D(Basis(Vector3.RIGHT, PI * 0.5), p + Vector3(0.1, 0.08, 0)), 0.03, 0.012, 8, BRASS, MeshKit.METAL)
	var l := OmniLight3D.new()
	l.position = p + Vector3(0, 0.3, 0.1)
	l.light_color = Color(1.0, 0.72, 0.42)
	l.light_energy = 1.6
	l.omni_range = 5.5
	l.omni_attenuation = 1.2
	l.shadow_enabled = true
	root.add_child(l)
	room_lights[room_lights.keys().back()].flicker.append([l, 1.6])


func _segment(a: Vector3, b: Vector3, thick: float, color: Color, kind: float) -> void:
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
	_kit.box(Transform3D(Basis(x, y, z), (a + b) * 0.5), Vector3(thick, thick, span), color, kind)


func _window_material() -> StandardMaterial3D:
	if _window_mat:
		return _window_mat
	_window_mat = StandardMaterial3D.new()
	_window_mat.albedo_color = Color(0.1, 0.12, 0.16)
	_window_mat.emission_enabled = true
	_window_mat.emission = Color(0.78, 0.88, 1.0)
	_window_mat.emission_energy_multiplier = 2.0
	_window_mat.roughness = 0.2
	return _window_mat


func _globe_material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	var img := Image.create(64, 32, false, Image.FORMAT_RGB8)
	var noise := FastNoiseLite.new()
	noise.frequency = 0.08
	noise.seed = 5
	for y in 32:
		for x in 64:
			var n := noise.get_noise_2d(x, y * 2.0)
			img.set_pixel(x, y, Color(0.75, 0.68, 0.45) if n > 0.15 else Color(0.38, 0.55, 0.62))
	m.albedo_texture = ImageTexture.create_from_image(img)
	m.roughness = 0.5
	return m


func _build_gallery(root: Node3D) -> void:
	var gallery := Node3D.new()
	gallery.name = "Gallery"
	root.add_child(gallery)
	gallery.position = Vector3(0, 14.2, 0)
	var kit := MeshKit.new(14)
	for k in 8:
		var a := TAU * k / 8.0
		var seg := Node3D.new()
		seg.rotation.y = -a
		gallery.add_child(seg)
		_collide(seg, Vector3(3.1, 0.0, 0.0), Vector3(1.7, 0.3, 2.7))
		var b := Basis(Vector3.UP, -a)
		# Piso de tablas, reborde y mensulas de hierro.
		for i in 5:
			kit.box(Transform3D(b, b * Vector3(2.35 + i * 0.32, 0.12, 0.0)), Vector3(0.3, 0.06, 2.72), WOOD_LIGHT.darkened(0.05 * (i % 2)), MeshKit.WOOD)
		kit.box(Transform3D(b, b * Vector3(3.1, -0.05, 0.0)), Vector3(1.7, 0.2, 2.7), WOOD, MeshKit.WOOD)
		kit.box(Transform3D(b * Basis(Vector3.BACK, 0.8), b * Vector3(2.9, -0.6, 0.0)), Vector3(0.08, 1.3, 0.08), IRON, MeshKit.METAL)
		# Baranda de hierro: montantes, pasamanos y barrotes.
		kit.box(Transform3D(b, b * Vector3(3.92, 1.15, 0.0)), Vector3(0.08, 0.06, 2.72), Color(0.75, 0.25, 0.22), MeshKit.METAL)
		kit.box(Transform3D(b, b * Vector3(3.92, 0.65, 0.0)), Vector3(0.05, 0.04, 2.72), IRON, MeshKit.METAL)
		kit.box(Transform3D(b, b * Vector3(3.92, 0.6, 1.3)), Vector3(0.07, 1.1, 0.07), IRON, MeshKit.METAL)
		for i in 6:
			kit.box(Transform3D(b, b * Vector3(3.92, 0.6, -1.1 + i * 0.44)), Vector3(0.025, 1.1, 0.025), IRON, MeshKit.METAL)
		# Baranda con colision para no caerse.
		_collide(seg, Vector3(3.95, 0.6, 0.0), Vector3(0.1, 1.2, 2.7))
	var mi := kit.instance(WorldMaterials.props(), "GalleryMesh")
	gallery.add_child(mi)


# --- utilidades -------------------------------------------------------------------------

func _interact(root: Node3D, pos: Vector3, prompt: String) -> Interactable:
	var it := Interactable.new()
	it.prompt = prompt
	it.radius = 2.2
	it.priority = 1.0
	it.position = pos
	root.add_child(it)
	return it


## Caja de colision sin mesh.
func _collide(root: Node3D, pos: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	body.position = pos
	root.add_child(body)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
