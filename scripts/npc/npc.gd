class_name Npc
extends CharacterBody3D
## Habitante de la isla. Sigue un horario (donde esta a cada hora y que hace
## ahi), camina con navegacion por el pueblo o en linea recta fuera de el, se
## mete a su casa de noche y conversa con Lia mirandola de frente.
##
## Cada entrada del horario: {from, to, anchor, activity, radius}
##   activity: "stand" (quieto), "wander" (pasea dentro de radius) o "home"
##   (camina hasta su puerta y entra; queda oculto hasta la siguiente entrada).
##   Opcionales: pose ("sit" o "work", al llegar), anim (animacion de
##   trabajo) y face (ancla hacia la que mira al llegar).
##
## Ademas: mira a Lia cuando la tiene cerca, la saluda con una burbuja al
## pasar, y cuando se cruza con un vecino a veces se quedan conversando.

signal talk_requested(npc: Npc)

## Distancias (m) para mirar a Lia, saludarla y conversar entre vecinos.
const LOOK_DISTANCE: float = 7.5
const GREET_DISTANCE: float = 5.0
const GREET_COOLDOWN: float = 75.0
const CHAT_LINE_TIME: float = 2.8

const WALK_SPEED: float = 1.3
const ARRIVE_DISTANCE: float = 0.9
const GRAVITY: float = 24.0
const WANDER_PAUSE: float = 5.0

@export var id: String = ""
@export var display_name: String = ""

var look: Dictionary = {}
var schedule: Array = []
## Nombre de ancla -> posicion en el mundo (las arma Villagers).
var anchors: Dictionary = {}
var day_night: DayNight
var use_navigation: bool = true
var is_home: bool = false
var is_talking: bool = false
var current_entry: Dictionary = {}
## Lia, para mirarla y saludarla (lo pone Villagers).
var player: Node3D
## Vecino con el que conversa, si hay.
var chat_partner: Npc
var bubble: SpeechBubble
var greet_cooldown: float = 0.0
var chat_cooldown: float = 0.0

var _target: Vector3
var _has_target: bool = false
var _wander_wait: float = 0.0
var _rng := RandomNumberGenerator.new()
var _agent: NavigationAgent3D
var _body: Node3D
var _interactable: Interactable
var _talk_partner: Node3D
## Puerta por donde entro a su casa (por ahi sale despues).
var _home_spot: Vector3
var _chat_time: float = 0.0
var _path_cache := PackedVector3Array()
var _path_i: int = 0
var _chat_next_line: float = 0.0
var _chat_speaks: bool = false
var _look_weight: float = 0.0
var _attention: float = 0.0


func _ready() -> void:
	collision_layer = 8
	collision_mask = 1
	_rng.seed = hash(id)
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.3
	capsule.height = 1.6 * float(look.get("height", 1.0))
	shape.shape = capsule
	shape.position = Vector3(0, capsule.height / 2.0, 0)
	add_child(shape)
	_body = FigureBuilder.build(self, look)
	bubble = SpeechBubble.new()
	bubble.name = "Bubble"
	bubble.position = Vector3(0, 2.05 * float(look.get("height", 1.0)), 0)
	add_child(bubble)
	greet_cooldown = _rng.randf_range(3.0, 12.0)
	chat_cooldown = _rng.randf_range(10.0, 40.0)
	_agent = NavigationAgent3D.new()
	_agent.path_desired_distance = 0.6
	_agent.target_desired_distance = ARRIVE_DISTANCE
	_agent.radius = 0.35
	add_child(_agent)
	_interactable = Interactable.new()
	_interactable.prompt = "Hablar con %s"
	_interactable.prompt_arg = display_name
	_interactable.position = Vector3(0, 1.0, 0)
	_interactable.interacted.connect(func(_by: Player) -> void: talk_requested.emit(self))
	add_child(_interactable)
	refresh_schedule(true)


## Entrada del horario para una hora del dia.
func entry_for(hour: float) -> Dictionary:
	for e in schedule:
		var from: float = e.from
		var to: float = e.to
		var inside := (hour >= from and hour < to) if from < to else (hour >= from or hour < to)
		if inside:
			return e
	return schedule[0] if not schedule.is_empty() else {}


func anchor_position(anchor: String) -> Vector3:
	return anchors.get(anchor, global_position)


## Revisa el horario. Con snap, aparece directo en su lugar (al cargar o en pruebas).
func refresh_schedule(snap: bool = false) -> void:
	if day_night == null or schedule.is_empty():
		return
	var e := entry_for(day_night.time_of_day)
	if e == current_entry and not snap:
		return
	var leaving_home: bool = is_home and e.get("activity") != "home"
	current_entry = e
	var spot := anchor_position(e.anchor)
	if leaving_home:
		_set_home(false)
		global_position = _home_spot
	if snap:
		global_position = spot
		velocity = Vector3.ZERO
		_set_home(e.activity == "home")
		_has_target = false
		return
	_set_target(spot)


## Vuelve a pedir el camino (cuando la navegacion termina de calcularse).
func repath() -> void:
	if _has_target and use_navigation:
		_agent.target_position = _target


func start_talk(partner: Node3D) -> void:
	if chat_partner:
		chat_partner.end_chat()
		end_chat()
	is_talking = true
	_talk_partner = partner
	velocity = Vector3.ZERO


func end_talk() -> void:
	is_talking = false
	_talk_partner = null
	greet_cooldown = GREET_COOLDOWN


## Puede ponerse a conversar con un vecino: no esta ocupado ni caminando.
func can_chat() -> bool:
	return visible and not is_home and not is_talking and chat_partner == null and chat_cooldown <= 0.0 and not _has_target


## Se queda conversando con otro vecino unos segundos. speaks_first decide
## quien abre la charla.
func start_chat(other: Npc, duration: float, speaks_first: bool) -> void:
	chat_partner = other
	_chat_time = duration
	_chat_speaks = speaks_first
	_chat_next_line = 0.3 if speaks_first else CHAT_LINE_TIME + 0.3


func end_chat() -> void:
	chat_partner = null
	chat_cooldown = _rng.randf_range(60.0, 120.0)


func is_chatting() -> bool:
	return chat_partner != null


func _set_target(point: Vector3) -> void:
	_target = point
	_has_target = true
	if use_navigation:
		_agent.target_position = point


func _set_home(value: bool) -> void:
	if value:
		_home_spot = global_position
	is_home = value
	visible = not value
	# Dentro de casa no se ve: no hace falta animarlo.
	var character := FigureBuilder.character_of(_body) if _body else null
	if character and character.animation_tree:
		character.animation_tree.active = not value
	_interactable.enabled = not value
	set_physics_process(true)
	collision_layer = 0 if value else 8


func _physics_process(delta: float) -> void:
	refresh_schedule()
	if is_home:
		return
	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	else:
		velocity.y = 0.0
	greet_cooldown -= delta
	chat_cooldown -= delta
	if is_talking:
		velocity.x = 0.0
		velocity.z = 0.0
		if _talk_partner and not _in_pose():
			_face(_talk_partner.global_position, delta * 8.0)
		move_and_slide()
		_animate(delta, false)
		return
	if chat_partner:
		_update_chat(delta)
		move_and_slide()
		_animate(delta, false)
		return
	_update_greeting(delta)
	var moving := false
	if _has_target:
		var next := _next_point()
		var to := Vector3(next.x - global_position.x, 0.0, next.z - global_position.z)
		var flat_dist := Vector2(_target.x - global_position.x, _target.z - global_position.z).length()
		if flat_dist <= ARRIVE_DISTANCE:
			_arrive()
		elif to.length() > 0.05:
			var dir := to.normalized()
			velocity.x = dir.x * WALK_SPEED
			velocity.z = dir.z * WALK_SPEED
			_face(global_position + dir, delta * 6.0)
			moving = true
	else:
		velocity.x = 0.0
		velocity.z = 0.0
		_update_wander(delta)
		if _attention > 0.0 and player and not _in_pose():
			_face(player.global_position, delta * 4.0)
		elif _in_pose() and current_entry.has("face"):
			_face(anchor_position(current_entry.face), delta * 4.0)
	if not moving:
		velocity.x = move_toward(velocity.x, 0.0, 10.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, 10.0 * delta)
	move_and_slide()
	_animate(delta, moving)


func _next_point() -> Vector3:
	if use_navigation and NavigationServer3D.map_get_iteration_id(_agent.get_navigation_map()) > 0 and not _agent.is_navigation_finished():
		_agent.get_next_path_position()
		# Se mide en el plano: sobre el empedrado o una rampa, el camino puede
		# quedar un poco mas alto o mas bajo que los pies, y eso no cuenta.
		var path := _agent.get_current_navigation_path()
		if path != _path_cache:
			_path_cache = path
			_path_i = 0
		# Se mide en el plano (sobre el empedrado el camino puede quedar un poco
		# mas alto que los pies) y el indice solo avanza: nunca vuelve atras.
		var me := Vector2(global_position.x, global_position.z)
		while _path_i < path.size() and me.distance_to(Vector2(path[_path_i].x, path[_path_i].z)) < 0.5:
			_path_i += 1
		if _path_i < path.size():
			return path[_path_i]
	return _target


func _arrive() -> void:
	_has_target = false
	velocity.x = 0.0
	velocity.z = 0.0
	if current_entry.get("activity") == "home":
		_set_home(true)
	_wander_wait = _rng.randf_range(1.0, WANDER_PAUSE)


func _update_wander(delta: float) -> void:
	if current_entry.get("activity") != "wander":
		return
	_wander_wait -= delta
	if _wander_wait > 0.0:
		return
	var center := anchor_position(current_entry.anchor)
	var r: float = current_entry.get("radius", 6.0)
	var a := _rng.randf() * TAU
	var p := center + Vector3(cos(a), 0.0, sin(a)) * _rng.randf_range(r * 0.3, r)
	p.y = IslandData.height_at(p.x, p.z)
	_set_target(p)


func _face(point: Vector3, weight: float) -> void:
	var to := point - global_position
	if Vector2(to.x, to.z).length() < 0.01:
		return
	var yaw := atan2(-to.x, -to.z)
	_body.rotation.y = lerp_angle(_body.rotation.y, yaw, clampf(weight, 0.0, 1.0))


func can_talk() -> bool:
	return _interactable.enabled and visible


## Hacia donde mira, como angulo (0 = -Z).
func facing_yaw() -> float:
	return _body.rotation.y


func _animate(delta: float, _moving: bool) -> void:
	var character := FigureBuilder.character_of(_body)
	if character == null:
		return
	character.speed = Vector2(velocity.x, velocity.z).length()
	var pose: String = current_entry.get("pose", "") if _in_pose() else ""
	# Sentado o agachado, la burbuja baja con la cabeza.
	var h := float(look.get("height", 1.0))
	bubble.position.y = (1.6 if pose != "" else 2.05) * h
	if is_talking or chat_partner:
		character.set_state(CharacterModel.State.SIT_TALK if pose == "sit" else CharacterModel.State.TALK)
	elif pose == "sit":
		character.set_state(CharacterModel.State.SIT)
	elif pose == "work":
		character.set_work_animation(current_entry.get("anim", "Fixing_Kneeling"))
		character.set_state(CharacterModel.State.WORK)
	else:
		character.set_state(CharacterModel.State.GROUND)
	_update_look(character, delta)


## Esta en su lugar haciendo su pose (sentado o trabajando).
func _in_pose() -> bool:
	if not current_entry.has("pose") or _has_target or is_home:
		return false
	var spot := anchor_position(current_entry.anchor)
	return Vector2(spot.x - global_position.x, spot.z - global_position.z).length() < 1.3


## Gira la cabeza hacia Lia (o hacia el vecino con el que conversa).
func _update_look(character: CharacterModel, delta: float) -> void:
	var target: Node3D = null
	if chat_partner:
		target = chat_partner
	elif _talk_partner:
		target = _talk_partner
	elif player and global_position.distance_to(player.global_position) < LOOK_DISTANCE:
		target = player
	_look_weight = move_toward(_look_weight, 1.0 if target else 0.0, delta * 2.0)
	if target:
		character.poser.look_target = target.global_position + Vector3.UP * 1.5
	character.poser.look_weight = _look_weight


## Saluda a Lia con una burbuja cuando pasa cerca, y se vuelve a mirarla.
func _update_greeting(delta: float) -> void:
	_attention = maxf(_attention - delta, 0.0)
	if player == null or greet_cooldown > 0.0 or not visible:
		return
	if global_position.distance_to(player.global_position) > GREET_DISTANCE:
		return
	var line := DialogueLibrary.bark(id)
	if line == "":
		return
	bubble.say(line, 2.8)
	greet_cooldown = GREET_COOLDOWN + _rng.randf_range(0.0, 30.0)
	_attention = 2.5


## Conversacion entre vecinos: se miran, se turnan para hablar y al final
## cada uno sigue con lo suyo.
func _update_chat(delta: float) -> void:
	velocity.x = 0.0
	velocity.z = 0.0
	if not is_instance_valid(chat_partner) or chat_partner.chat_partner != self or chat_partner.is_talking:
		end_chat()
		return
	if not _in_pose():
		_face(chat_partner.global_position, delta * 5.0)
	_chat_time -= delta
	_chat_next_line -= delta
	if _chat_next_line <= 0.0:
		_chat_next_line = CHAT_LINE_TIME * 2.0
		bubble.say(DialogueLibrary.chatter(id), CHAT_LINE_TIME - 0.2)
	if _chat_time <= 0.0:
		end_chat()
