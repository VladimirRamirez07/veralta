class_name DialogueCamera
extends Node3D
## Camara de las conversaciones. Al hablar con alguien la camara deja a Lia
## y busca un plano de cine: primero un plano de los dos, y despues, linea a
## linea, un plano por encima del hombro de quien escucha hacia quien habla.
## Cada cambio de plano es un viaje corto y suave, con un leve respiro para
## que la imagen no quede muerta. Si una pared tapa el plano, la camara se
## acerca. Al terminar vuelve a la camara de juego.

const BLEND_IN: float = 0.6
const SHOT_BLEND: float = 0.55
const BLEND_OUT: float = 0.5
## Distancia de la camara detras del hombro y corrimiento lateral.
const SHOULDER_BACK: float = 1.5
const SHOULDER_SIDE: float = 0.72
const WIDE_DISTANCE: float = 3.4

var camera: Camera3D
var active: bool = false
var player: Player
var partner: Node3D
## "wide", "partner" (habla el otro) o "lia" (habla Lia).
var shot: String = ""

var _from: Transform3D
var _to: Transform3D
var _t: float = 1.0
var _blend_time: float = 0.5
var _leaving: bool = false
var _time: float = 0.0
var _lines: int = 0


func _ready() -> void:
	camera = Camera3D.new()
	camera.name = "DialogueCam"
	camera.fov = 48.0
	camera.far = 2000.0
	add_child(camera)


## Empieza a filmar una conversacion entre Lia y who.
func begin(who_player: Player, who: Node3D) -> void:
	player = who_player
	partner = who
	active = true
	_leaving = false
	camera.global_transform = player.camera_rig.camera.global_transform
	camera.make_current()
	_go(_shot_transform("wide"), BLEND_IN)
	shot = "wide"
	_lines = 0


## Cambia de plano segun quien habla.
func focus_speaker(speaker: String) -> void:
	if not active or _leaving:
		return
	_lines += 1
	# La primera linea se ve en el plano de los dos.
	if _lines == 1:
		return
	var next := "lia" if speaker == "Lía" else "partner"
	if next == shot:
		return
	shot = next
	_go(_shot_transform(next), SHOT_BLEND)


## Vuelve a la camara de juego.
func end() -> void:
	if not active:
		return
	_leaving = true
	_go(player.camera_rig.camera.global_transform, BLEND_OUT)


func _go(target: Transform3D, time: float) -> void:
	_from = camera.global_transform
	_to = target
	_t = 0.0
	_blend_time = time


func _process(delta: float) -> void:
	if not active:
		return
	_time += delta
	if _leaving:
		# La camara de juego puede moverse mientras volvemos.
		_to = player.camera_rig.camera.global_transform
	_t = minf(_t + delta / maxf(_blend_time, 0.01), 1.0)
	var k := smoothstep(0.0, 1.0, _t)
	var xform := _from.interpolate_with(_to, k)
	if not _leaving:
		# Respiro: un vaiven muy leve de camara en mano.
		xform.origin += Vector3(sin(_time * 0.7) * 0.02, sin(_time * 0.9) * 0.015, 0.0)
	camera.global_transform = xform
	if _leaving and _t >= 1.0:
		active = false
		player.camera_rig.camera.make_current()


## Transformacion de un plano: "wide", "partner" o "lia".
func _shot_transform(kind: String) -> Transform3D:
	var lia := player.global_position + Vector3.UP * 1.55
	var other := partner.global_position + Vector3.UP * _head_height(partner)
	var dir := other - lia
	dir.y = 0.0
	if dir.length() < 0.1:
		dir = Vector3.FORWARD
	dir = dir.normalized()
	var side := dir.cross(Vector3.UP).normalized()
	var eye: Vector3
	var look: Vector3
	match kind:
		"partner":
			# Por encima del hombro derecho de Lia, mirando a quien habla.
			eye = lia - dir * SHOULDER_BACK + side * SHOULDER_SIDE + Vector3.UP * 0.12
			look = other + Vector3.DOWN * 0.08
		"lia":
			# Por encima del hombro de quien escucha, mirando a Lia.
			eye = other + dir * SHOULDER_BACK - side * SHOULDER_SIDE + Vector3.UP * 0.12
			look = lia + Vector3.DOWN * 0.08
		_:
			var mid := (lia + other) * 0.5
			eye = mid + side * WIDE_DISTANCE + Vector3.UP * 0.35 - dir * 0.6
			look = mid + Vector3.DOWN * 0.2
	eye = _unblocked(look, eye)
	return Transform3D(Basis(), eye).looking_at(look, Vector3.UP)


## Si algo tapa la vista entre el punto mirado y la camara, la acerca.
func _unblocked(look: Vector3, eye: Vector3) -> Vector3:
	var space := get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(look, eye, 1)
	var exclude: Array[RID] = [player.get_rid()]
	if partner is CollisionObject3D:
		exclude.append((partner as CollisionObject3D).get_rid())
	query.exclude = exclude
	var hit := space.intersect_ray(query)
	if hit.is_empty():
		return eye
	var p: Vector3 = hit.position
	return p + (look - p).normalized() * 0.25


static func _head_height(who: Node3D) -> float:
	if who is Npc:
		return 1.55 * float((who as Npc).look.get("height", 1.0))
	return 0.6
