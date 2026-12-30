class_name Player
extends CharacterBody3D
## Lia, la protagonista. Movimiento en tercera persona relativo a la camara:
## caminar, correr, salto de altura variable con coyote time y buffer de salto.
## La gravedad sale de la altura y los tiempos del salto, asi que se ajusta
## el salto en metros y segundos en lugar de tocar fuerzas.
##
## Ademas de andar por tierra, Lia nada (en el mar y en la poza), escala las
## paredes de roca marcadas (con los guantes) y planea con el velero. Escalar
## y nadar rapido gastan resistencia, que se recupera al pisar tierra.

signal jumped
signal landed(fall_speed: float)
signal mode_changed(mode: int)
signal stamina_changed(value: float, maximum: float)

enum Mode { GROUND, SWIM, CLIMB, GLIDE }

@export_group("Movimiento")
@export var walk_speed: float = 4.5
@export var sprint_speed: float = 7.5
@export var acceleration: float = 32.0
@export var deceleration: float = 40.0
@export var air_acceleration: float = 10.0
@export var turn_speed: float = 12.0

@export_group("Salto")
## Altura maxima del salto en metros, medida desde los pies.
@export var jump_height: float = 1.4
@export var jump_time_to_peak: float = 0.38
@export var jump_time_to_fall: float = 0.30
## Al soltar el boton antes de la cima, la velocidad de subida se multiplica por esto.
@export_range(0.0, 1.0) var jump_cut: float = 0.45
@export var coyote_time: float = 0.12
@export var jump_buffer: float = 0.12
@export var max_fall_speed: float = 30.0

@export_group("Nado")
@export var swim_speed: float = 2.8
@export var swim_sprint_speed: float = 4.4
## Profundidad del agua (desde los pies) a partir de la cual Lia nada.
@export var swim_depth: float = 1.05
## Que tan hundidos quedan los pies bajo la superficie al flotar.
@export var float_depth: float = 1.2

@export_group("Escalada")
@export var climb_speed: float = 2.2
@export var climb_jump_height: float = 1.6
@export var climb_jump_cost: float = 20.0

@export_group("Planeo")
@export var glide_speed: float = 8.0
@export var glide_sink: float = 2.0
@export var glide_turn_accel: float = 7.0

@export_group("Resistencia")
@export var max_stamina: float = 100.0
@export var climb_drain_moving: float = 9.0
@export var climb_drain_idle: float = 3.0
@export var swim_sprint_drain: float = 14.0
@export var stamina_regen: float = 32.0

## Se desactiva en dialogos, menus y cinematicas.
var input_enabled: bool = true
var is_sprinting: bool = false
var mode: int = Mode.GROUND
var stamina: float = 100.0
## Herramientas que se ganan en los miradores (las activa la isla).
var can_climb: bool = false
var can_glide: bool = false
## Normal de la pared que se esta escalando.
var wall_normal: Vector3 = Vector3.ZERO
## Altura de la superficie del agua donde nada (o -INF fuera del agua).
var water_level: float = -INF
## Lia esta dentro de un interior (la posada, el taller o el faro).
var in_interior: bool = false

var _coyote_left: float = 0.0
var _buffer_left: float = 0.0
var _is_jumping: bool = false
var _was_on_floor: bool = true
var _push_left: float = 0.0
var _regrab_left: float = 0.0
var _exhausted: bool = false

@onready var model: Node3D = $Model
@onready var camera_rig: CameraRig = $CameraRig
@onready var lantern: Lantern = $Model/Body/Lantern


func _ready() -> void:
	floor_max_angle = deg_to_rad(46.0)
	floor_snap_length = 0.35
	floor_constant_speed = true
	stamina = max_stamina
	camera_rig.follow(self)


## Velocidad inicial del salto que alcanza jump_height en jump_time_to_peak.
func jump_velocity() -> float:
	return 2.0 * jump_height / jump_time_to_peak


func gravity_rising() -> float:
	return 2.0 * jump_height / (jump_time_to_peak * jump_time_to_peak)


func gravity_falling() -> float:
	return 2.0 * jump_height / (jump_time_to_fall * jump_time_to_fall)


## Entrada cruda de movimiento (x: derecha, y: hacia atras).
func move_input() -> Vector2:
	if not input_enabled:
		return Vector2.ZERO
	return Input.get_vector("move_left", "move_right", "move_forward", "move_back")


## Direccion de movimiento en el mundo segun la entrada y la orientacion de la camara.
func move_direction() -> Vector3:
	var input := move_input()
	var dir := Vector3(input.x, 0.0, input.y).rotated(Vector3.UP, camera_rig.yaw())
	return dir.limit_length(1.0)


func horizontal_speed() -> float:
	return Vector2(velocity.x, velocity.z).length()


## Hacia donde mira el modelo, en el plano.
func facing() -> Vector3:
	return Vector3(-sin(model.rotation.y), 0.0, -cos(model.rotation.y))


func is_swimming() -> bool:
	return mode == Mode.SWIM


func is_climbing() -> bool:
	return mode == Mode.CLIMB


func is_gliding() -> bool:
	return mode == Mode.GLIDE


func _physics_process(delta: float) -> void:
	_push_left = maxf(_push_left - delta, 0.0)
	_regrab_left = maxf(_regrab_left - delta, 0.0)
	water_level = IslandData.water_level_at(global_position.x, global_position.z)
	match mode:
		Mode.SWIM:
			_physics_swim(delta)
		Mode.CLIMB:
			_physics_climb(delta)
		Mode.GLIDE:
			_physics_glide(delta)
		_:
			_physics_ground(delta)


# --- tierra ----------------------------------------------------------------------------

func _physics_ground(delta: float) -> void:
	var on_floor := is_on_floor()
	_update_timers(delta, on_floor)
	if on_floor:
		_regen_stamina(delta)
	_apply_gravity(delta, on_floor)
	_try_jump()
	if mode != Mode.GROUND:
		return
	_move_horizontal(delta, on_floor)
	var fall_speed := -velocity.y
	move_and_slide()
	_check_landing(fall_speed)
	if _water_depth() > swim_depth:
		_set_mode(Mode.SWIM)
	elif not is_on_floor() or move_direction().length() > 0.5:
		_try_grab_wall()


## Empuje externo (las Sombras). Durante un instante Lia pierde el control.
func apply_push(impulse: Vector3, duration: float = 0.45) -> void:
	if mode == Mode.CLIMB or mode == Mode.GLIDE:
		_set_mode(Mode.GROUND)
	velocity += impulse
	_push_left = duration


func is_being_pushed() -> bool:
	return _push_left > 0.0


func _update_timers(delta: float, on_floor: bool) -> void:
	if on_floor:
		_coyote_left = coyote_time
		if velocity.y <= 0.0:
			_is_jumping = false
	else:
		_coyote_left = maxf(_coyote_left - delta, 0.0)
	if input_enabled and Input.is_action_just_pressed("jump"):
		_buffer_left = jump_buffer
	else:
		_buffer_left = maxf(_buffer_left - delta, 0.0)


func _apply_gravity(delta: float, on_floor: bool) -> void:
	if on_floor and velocity.y <= 0.0:
		return
	var rising := velocity.y > 0.0
	velocity.y -= (gravity_rising() if rising else gravity_falling()) * delta
	velocity.y = maxf(velocity.y, -max_fall_speed)
	# Salto variable: soltar el boton corta la subida una sola vez.
	if _is_jumping and rising and not Input.is_action_pressed("jump"):
		velocity.y *= jump_cut
		_is_jumping = false


func _try_jump() -> void:
	if _buffer_left <= 0.0:
		return
	if _coyote_left > 0.0:
		velocity.y = jump_velocity()
		_buffer_left = 0.0
		_coyote_left = 0.0
		_is_jumping = true
		jumped.emit()
	elif can_glide and velocity.y < 1.0 and _height_above_ground() > 2.2:
		# En el aire, sin salto disponible: se abre el velero.
		_buffer_left = 0.0
		_set_mode(Mode.GLIDE)


func _move_horizontal(delta: float, on_floor: bool) -> void:
	var dir := move_direction()
	is_sprinting = input_enabled and Input.is_action_pressed("sprint") and dir.length() > 0.1
	var target_speed := sprint_speed if is_sprinting else walk_speed
	var target := dir * target_speed
	var horizontal := Vector3(velocity.x, 0.0, velocity.z)
	var rate: float
	if _push_left > 0.0:
		# Mientras la empujan, frena poco a poco y no responde a la entrada.
		target = Vector3.ZERO
		rate = air_acceleration
	elif not on_floor:
		rate = air_acceleration
	elif dir.length() > 0.01:
		rate = acceleration
	else:
		rate = deceleration
	horizontal = horizontal.move_toward(target, rate * delta)
	velocity.x = horizontal.x
	velocity.z = horizontal.z
	_turn_toward(dir, delta)


func _turn_toward(dir: Vector3, delta: float) -> void:
	if dir.length() > 0.1:
		var target_angle := atan2(-dir.x, -dir.z)
		model.rotation.y = lerp_angle(model.rotation.y, target_angle, minf(turn_speed * delta, 1.0))


func _check_landing(fall_speed: float) -> void:
	var on_floor := is_on_floor()
	if on_floor and not _was_on_floor:
		landed.emit(maxf(fall_speed, 0.0))
	_was_on_floor = on_floor


# --- nado ------------------------------------------------------------------------------

func _water_depth() -> float:
	if water_level == -INF:
		return 0.0
	return water_level - global_position.y


func _physics_swim(delta: float) -> void:
	if water_level == -INF or (_water_depth() < swim_depth - 0.25 and is_on_floor()):
		_set_mode(Mode.GROUND)
		return
	var dir := move_direction()
	is_sprinting = input_enabled and Input.is_action_pressed("sprint") and dir.length() > 0.1 and not _exhausted
	if is_sprinting:
		_use_stamina(swim_sprint_drain * delta)
	else:
		_regen_stamina(delta * 0.35)
	var target := dir * (swim_sprint_speed if is_sprinting else swim_speed)
	var horizontal := Vector3(velocity.x, 0.0, velocity.z).move_toward(target, 9.0 * delta)
	velocity.x = horizontal.x
	velocity.z = horizontal.z
	# Flota: los pies buscan quedar float_depth bajo la superficie.
	var target_y := water_level - float_depth
	velocity.y = clampf((target_y - global_position.y) * 5.0, -4.0, 3.0)
	_turn_toward(dir, delta)
	if input_enabled and Input.is_action_just_pressed("jump"):
		# Un impulso para salir del agua a una orilla baja.
		velocity.y = jump_velocity() * 0.75
		_set_mode(Mode.GROUND)
		jumped.emit()
	move_and_slide()
	if mode == Mode.SWIM and dir.length() > 0.3:
		_try_grab_wall()


# --- escalada --------------------------------------------------------------------------

## Pared escalable delante de Lia, a la altura del pecho: {position, normal} o {}.
func _wall_ahead(direction: Vector3, height: float = 1.0, reach: float = 0.85) -> Dictionary:
	var space := get_world_3d().direct_space_state
	var from := global_position + Vector3.UP * height
	var query := PhysicsRayQueryParameters3D.create(from, from + direction.normalized() * reach)
	query.exclude = [get_rid()]
	var hit := space.intersect_ray(query)
	if hit.is_empty():
		return {}
	var collider: Object = hit.collider
	if not (collider is Node and (collider as Node).is_in_group("climbable")):
		return {}
	var n: Vector3 = hit.normal
	if absf(n.y) > 0.4:
		return {}
	return hit


func _try_grab_wall() -> void:
	if not can_climb or _regrab_left > 0.0 or _exhausted or not input_enabled:
		return
	var dir := move_direction()
	if dir.length() < 0.3:
		return
	var hit := _wall_ahead(dir)
	if hit.is_empty():
		return
	var n: Vector3 = hit.normal
	if dir.dot(-Vector3(n.x, 0.0, n.z).normalized()) < 0.5:
		return
	wall_normal = Vector3(n.x, 0.0, n.z).normalized()
	_set_mode(Mode.CLIMB)


func _physics_climb(delta: float) -> void:
	var hit := _wall_ahead(-wall_normal, 1.0, 1.2)
	if hit.is_empty():
		# Sin pared al pecho: si hay suelo encima del borde, Lia sube.
		if not _try_mantle():
			_drop_from_wall(Vector3.ZERO)
		return
	var n: Vector3 = hit.normal
	wall_normal = Vector3(n.x, 0.0, n.z).normalized()
	model.rotation.y = atan2(wall_normal.x, wall_normal.z)
	var input := move_input()
	var right := Vector3.UP.cross(wall_normal).normalized()
	var move := right * input.x + Vector3.UP * -input.y
	move = move.limit_length(1.0) * climb_speed
	_use_stamina((climb_drain_moving if move.length() > 0.1 else climb_drain_idle) * delta)
	if _exhausted:
		_drop_from_wall(wall_normal * 1.5)
		return
	if input_enabled and Input.is_action_just_pressed("jump"):
		if input.y < -0.3 and stamina >= climb_jump_cost:
			# Salto hacia arriba por la pared.
			_use_stamina(climb_jump_cost)
			velocity = Vector3.UP * sqrt(2.0 * 9.0 * climb_jump_height) - wall_normal * 0.5
			move_and_slide()
			jumped.emit()
			return
		_drop_from_wall(wall_normal * 4.0 + Vector3.UP * 4.5)
		jumped.emit()
		return
	# Un poco de empuje contra la pared para no despegarse.
	velocity = move - wall_normal * 0.8
	move_and_slide()
	if input.y > 0.3 and is_on_floor():
		_set_mode(Mode.GROUND)
	elif move.y > 0.0 and _wall_ahead(-wall_normal, 1.75, 1.2).is_empty():
		_try_mantle()


## Sube al borde de la pared si hay suelo firme encima.
func _try_mantle() -> bool:
	var space := get_world_3d().direct_space_state
	var top := global_position - wall_normal * 0.9 + Vector3.UP * 2.8
	var query := PhysicsRayQueryParameters3D.create(top, top + Vector3.DOWN * 3.2)
	query.exclude = [get_rid()]
	var hit := space.intersect_ray(query)
	if hit.is_empty() or (hit.normal as Vector3).y < 0.7:
		return false
	global_position = (hit.position as Vector3) + Vector3.UP * 0.05
	velocity = Vector3.ZERO
	_set_mode(Mode.GROUND)
	return true


func _drop_from_wall(push: Vector3) -> void:
	velocity = push
	_regrab_left = 0.35
	_set_mode(Mode.GROUND)


# --- planeo ----------------------------------------------------------------------------

func _height_above_ground() -> float:
	return global_position.y - IslandData.height_at(global_position.x, global_position.z)


func _physics_glide(delta: float) -> void:
	if is_on_floor():
		_set_mode(Mode.GROUND)
		landed.emit(-velocity.y)
		return
	if _water_depth() > swim_depth * 0.5:
		_set_mode(Mode.SWIM)
		return
	if input_enabled and Input.is_action_just_pressed("jump"):
		# Cerrar el velero.
		_set_mode(Mode.GROUND)
		return
	var dir := move_direction()
	var forward := dir if dir.length() > 0.1 else facing() * 0.6
	var horizontal := Vector3(velocity.x, 0.0, velocity.z).move_toward(forward * glide_speed, glide_turn_accel * delta)
	velocity.x = horizontal.x
	velocity.z = horizontal.z
	velocity.y = maxf(velocity.y - gravity_falling() * delta, -glide_sink)
	_turn_toward(dir, delta * 0.6)
	move_and_slide()
	if dir.length() > 0.3:
		_try_grab_wall()


# --- resistencia y modos -----------------------------------------------------------------

func _use_stamina(amount: float) -> void:
	var before := stamina
	stamina = maxf(stamina - amount, 0.0)
	if stamina <= 0.0:
		_exhausted = true
	if stamina != before:
		stamina_changed.emit(stamina, max_stamina)


func _regen_stamina(delta: float) -> void:
	if stamina >= max_stamina:
		return
	stamina = minf(stamina + stamina_regen * delta, max_stamina)
	# Agotada, no vuelve a escalar hasta recuperar un tercio.
	if _exhausted and stamina > max_stamina * 0.33:
		_exhausted = false
	stamina_changed.emit(stamina, max_stamina)


func refill_stamina() -> void:
	stamina = max_stamina
	_exhausted = false
	stamina_changed.emit(stamina, max_stamina)


func _set_mode(new_mode: int) -> void:
	if new_mode == mode:
		return
	mode = new_mode
	_is_jumping = false
	if mode != Mode.GROUND:
		_coyote_left = 0.0
		_buffer_left = 0.0
	if mode == Mode.GLIDE:
		velocity.y = maxf(velocity.y, -glide_sink)
	mode_changed.emit(mode)


## Coloca a Lia en un punto y mirando hacia un angulo, sin velocidad.
func teleport(point: Vector3, facing_yaw: float = 0.0) -> void:
	global_position = point
	velocity = Vector3.ZERO
	model.rotation.y = facing_yaw
	_set_mode(Mode.GROUND)
	camera_rig.snap_behind(facing_yaw)
