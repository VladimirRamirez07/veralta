class_name Interiors
extends Node3D
## Los tres interiores que usa la historia: la posada de Marisol (con la cama
## para pasar la noche), el taller de Elias (su libreta y el mapa en blanco) y
## el faro de Ulises (la escalera sube a la galeria de la linterna). Las demas
## casas quedan cerradas.
##
## Cada interior es una habitacion armada muy por debajo de la isla, justo
## bajo su puerta. Entrar y salir es un fundido a negro y un salto de Lia.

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
const CLOTH := Color(0.72, 0.3, 0.26)
const PAPER := Color(0.95, 0.91, 0.8)
const LAMP := Color(1.0, 0.78, 0.45)

## Cada interior: nombre, ancla de la puerta afuera (de Villagers), tamano.
const ROOMS := {
	"posada": {"name": "Posada de Marisol", "door": "posada_door", "size": Vector3(12.0, 4.0, 9.0)},
	"taller": {"name": "Taller de Elías", "door": "casa_1_door", "size": Vector3(10.0, 4.0, 8.0)},
	"faro": {"name": "Faro de Ulises", "door": "lighthouse_door", "size": Vector3(8.0, 5.0, 8.0)},
}

var player: Player
var overlay: CinemaOverlay
var kiko: Kiko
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
	var h := size * 0.5
	# Piso, techo y paredes (con colision).
	_block(root, Vector3(0, -0.25, 0), Vector3(size.x, 0.5, size.z), FLOOR)
	_block(root, Vector3(0, size.y + 0.25, 0), Vector3(size.x, 0.5, size.z), WALL_DARK)
	_block(root, Vector3(0, h.y, -h.z - 0.25), Vector3(size.x, size.y, 0.5), WALL)
	_block(root, Vector3(0, h.y, h.z + 0.25), Vector3(size.x, size.y, 0.5), WALL)
	_block(root, Vector3(-h.x - 0.25, h.y, 0), Vector3(0.5, size.y, size.z), WALL)
	_block(root, Vector3(h.x + 0.25, h.y, 0), Vector3(0.5, size.y, size.z), WALL)
	# Zocalo de madera.
	for z in [-h.z + 0.05, h.z - 0.05]:
		_deco(root, Vector3(0, 0.4, z), Vector3(size.x, 0.8, 0.1), WALL_DARK)
	# Puerta de salida en la pared sur.
	_deco(root, Vector3(0, 1.1, h.z - 0.02), Vector3(1.3, 2.2, 0.1), WOOD)
	inside[id] = root.global_position + Vector3(0, 0.1, h.z - 1.6)
	var exit_it := Interactable.new()
	exit_it.prompt = "Salir"
	exit_it.radius = 2.0
	exit_it.priority = 0.5
	exit_it.position = Vector3(0, 1.0, h.z - 0.6)
	exit_it.interacted.connect(func(_by: Player) -> void: exit())
	root.add_child(exit_it)
	# Luz calida del cuarto.
	var light := OmniLight3D.new()
	light.light_color = LAMP
	light.light_energy = 1.6
	light.omni_range = maxf(size.x, size.z) * 1.1
	light.position = Vector3(0, size.y - 0.6, 0)
	light.shadow_enabled = true
	root.add_child(light)
	_deco(root, Vector3(0, size.y - 0.3, 0), Vector3(0.4, 0.4, 0.4), LAMP, 2.0)
	match id:
		"posada":
			_furnish_posada(root, size)
		"taller":
			_furnish_taller(root, size)
		"faro":
			_furnish_faro(root, size)


func _furnish_posada(root: Node3D, size: Vector3) -> void:
	var h := size * 0.5
	# La cama de Lia, en la esquina del fondo.
	var bed := Vector3(h.x - 1.4, 0, -h.z + 1.6)
	_block(root, bed + Vector3(0, 0.3, 0), Vector3(2.0, 0.6, 2.8), WOOD)
	_deco(root, bed + Vector3(0, 0.68, 0.2), Vector3(1.8, 0.16, 2.3), CLOTH)
	_deco(root, bed + Vector3(0, 0.75, -1.05), Vector3(1.4, 0.2, 0.5), PAPER)
	var it := _interact(root, bed + Vector3(-1.4, 0.8, 0.4), "Dormir hasta la mañana")
	it.interacted.connect(func(_by: Player) -> void: sleep_requested.emit())
	# Mostrador de la pulperia y mesas.
	_block(root, Vector3(-h.x + 1.0, 0.55, 0), Vector3(1.2, 1.1, 5.0), WOOD)
	for p in [Vector3(-1.0, 0, 1.5), Vector3(1.6, 0, 0.0)]:
		_block(root, p + Vector3(0, 0.4, 0), Vector3(1.4, 0.8, 1.4), WOOD)
		_deco(root, p + Vector3(0, 0.82, 0), Vector3(1.5, 0.05, 1.5), PAPER)
	# Estantes con frascos.
	for k in 3:
		_deco(root, Vector3(-h.x + 0.3, 1.4 + k * 0.6, 0), Vector3(0.4, 0.06, 4.0), WOOD)
		for j in 5:
			var color := [Color(0.85, 0.6, 0.3), Color(0.5, 0.7, 0.4), Color(0.8, 0.4, 0.4)][(j + k) % 3] as Color
			_deco(root, Vector3(-h.x + 0.3, 1.58 + k * 0.6, -1.6 + j * 0.8), Vector3(0.22, 0.3, 0.22), color)


func _furnish_taller(root: Node3D, size: Vector3) -> void:
	var h := size * 0.5
	# El escritorio de Elias con la libreta.
	var desk := Vector3(0, 0, -h.z + 1.2)
	_block(root, desk + Vector3(0, 0.45, 0), Vector3(3.0, 0.9, 1.3), WOOD)
	_deco(root, desk + Vector3(-0.3, 0.93, 0.1), Vector3(0.5, 0.06, 0.38), Color(0.35, 0.22, 0.16))
	_deco(root, desk + Vector3(0.7, 0.92, 0.0), Vector3(0.9, 0.02, 0.6), PAPER)
	var it := _interact(root, desk + Vector3(0, 0.9, 1.2), "Leer la libreta de Elías")
	it.interacted.connect(func(_by: Player) -> void: notebook_read.emit())
	# El mapa en blanco clavado en la pared.
	_deco(root, Vector3(0, 2.3, -h.z + 0.05), Vector3(3.6, 1.8, 0.04), PAPER)
	_deco(root, Vector3(0, 2.3, -h.z + 0.03), Vector3(3.8, 2.0, 0.02), WOOD)
	# Estantes con rollos de mapas y la mesa de trabajo.
	_block(root, Vector3(h.x - 0.6, 1.2, 0), Vector3(0.9, 2.4, 4.5), WOOD)
	for k in 6:
		_deco(root, Vector3(h.x - 1.1, 0.5 + (k % 3) * 0.75, -1.5 + floori(k / 3.0) * 3.0), Vector3(0.12, 0.12, 1.2), PAPER)
	_block(root, Vector3(-h.x + 1.5, 0.45, 1.0), Vector3(2.0, 0.9, 1.4), WOOD)
	# Un globo terraqueo hecho a mano.
	var globe := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.35
	sphere.height = 0.7
	globe.mesh = sphere
	globe.material_override = _mat(Color(0.45, 0.62, 0.7))
	globe.position = Vector3(-h.x + 1.5, 1.3, 1.0)
	root.add_child(globe)


func _furnish_faro(root: Node3D, size: Vector3) -> void:
	var h := size * 0.5
	# Escalera de caracol: escalones alrededor de un poste.
	_block(root, Vector3(h.x - 1.6, size.y * 0.5, -h.z + 1.6), Vector3(0.4, size.y, 0.4), WOOD)
	for k in 10:
		var a := TAU * k / 10.0
		var step := Vector3(h.x - 1.6 + cos(a) * 0.9, 0.3 + k * 0.4, -h.z + 1.6 + sin(a) * 0.9)
		_deco(root, step, Vector3(1.0, 0.1, 0.5), WOOD).rotation.y = -a
	var it := _interact(root, Vector3(h.x - 2.8, 1.0, -h.z + 2.4), "Subir a la linterna")
	it.interacted.connect(func(_by: Player) -> void: travel("", gallery_point))
	# El escritorio de Ulises y su catre.
	_block(root, Vector3(-h.x + 1.0, 0.45, -1.0), Vector3(1.4, 0.9, 2.4), WOOD)
	_deco(root, Vector3(-h.x + 1.0, 0.92, -1.4), Vector3(0.8, 0.02, 0.6), PAPER)
	_block(root, Vector3(-h.x + 1.0, 0.3, 2.0), Vector3(1.6, 0.6, 2.2), WOOD)
	_deco(root, Vector3(-h.x + 1.0, 0.65, 2.0), Vector3(1.4, 0.12, 2.0), Color(0.36, 0.42, 0.5))


func _build_gallery(root: Node3D) -> void:
	var gallery := Node3D.new()
	gallery.name = "Gallery"
	root.add_child(gallery)
	gallery.position = Vector3(0, 14.2, 0)
	for k in 8:
		var a := TAU * k / 8.0
		var seg := Node3D.new()
		seg.rotation.y = -a
		gallery.add_child(seg)
		_block(seg, Vector3(3.1, 0.0, 0.0), Vector3(1.7, 0.3, 2.7), WOOD)
		_deco(seg, Vector3(3.9, 0.55, 0.0), Vector3(0.08, 0.8, 2.7), Color(0.75, 0.25, 0.22))
		# Baranda con colision para no caerse.
		var rail := StaticBody3D.new()
		rail.position = Vector3(3.95, 0.6, 0.0)
		seg.add_child(rail)
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(0.1, 1.2, 2.7)
		shape.shape = box
		rail.add_child(shape)


# --- utilidades -------------------------------------------------------------------------

func _interact(root: Node3D, pos: Vector3, prompt: String) -> Interactable:
	var it := Interactable.new()
	it.prompt = prompt
	it.radius = 2.2
	it.priority = 1.0
	it.position = pos
	root.add_child(it)
	return it


func _mat(color: Color, emission: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.95
	if emission > 0.0:
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = emission
	return m


func _deco(root: Node3D, pos: Vector3, size: Vector3, color: Color, emission: float = 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mi.mesh = box
	mi.material_override = _mat(color, emission)
	mi.position = pos
	root.add_child(mi)
	return mi


func _block(root: Node3D, pos: Vector3, size: Vector3, color: Color) -> void:
	var body := StaticBody3D.new()
	body.position = pos
	root.add_child(body)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.material_override = _mat(color)
	body.add_child(mi)
