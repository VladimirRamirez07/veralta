class_name Player
extends CharacterBody3D
## Lia, la protagonista. Movimiento en tercera persona relativo a la camara:
## caminar, correr, salto de altura variable con coyote time y buffer de salto.
## La gravedad sale de la altura y los tiempos del salto, asi que se ajusta
## el salto en metros y segundos en lugar de tocar fuerzas.

signal jumped
signal landed(fall_speed: float)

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

## Se desactiva en dialogos, menus y cinematicas.
var input_enabled: bool = true
var is_sprinting: bool = false

var _coyote_left: float = 0.0
var _buffer_left: float = 0.0
var _is_jumping: bool = false
var _was_on_floor: bool = true
var _push_left: float = 0.0

@onready var model: Node3D = $Model
@onready var camera_rig: CameraRig = $CameraRig
@onready var lantern: Lantern = $Model/Body/Lantern


func _ready() -> void:
	floor_max_angle = deg_to_rad(46.0)
	floor_snap_length = 0.35
	floor_constant_speed = true
	camera_rig.follow(self)


## Velocidad inicial del salto que alcanza jump_height en jump_time_to_peak.
func jump_velocity() -> float:
	return 2.0 * jump_height / jump_time_to_peak


func gravity_rising() -> float:
	return 2.0 * jump_height / (jump_time_to_peak * jump_time_to_peak)


func gravity_falling() -> float:
	return 2.0 * jump_height / (jump_time_to_fall * jump_time_to_fall)


## Direccion de movimiento en el mundo segun la entrada y la orientacion de la camara.
func move_direction() -> Vector3:
	if not input_enabled:
		return Vector3.ZERO
	var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var dir := Vector3(input.x, 0.0, input.y).rotated(Vector3.UP, camera_rig.yaw())
	return dir.limit_length(1.0)


func horizontal_speed() -> float:
	return Vector2(velocity.x, velocity.z).length()


func _physics_process(delta: float) -> void:
	var on_floor := is_on_floor()
	_update_timers(delta, on_floor)
	_apply_gravity(delta, on_floor)
	_try_jump()
	_move_horizontal(delta, on_floor)
	var fall_speed := -velocity.y
	move_and_slide()
	_check_landing(fall_speed)


## Empuje externo (las Sombras). Durante un instante Lia pierde el control.
func apply_push(impulse: Vector3, duration: float = 0.45) -> void:
	velocity += impulse
	_push_left = duration


func is_being_pushed() -> bool:
	return _push_left > 0.0


func _update_timers(delta: float, on_floor: bool) -> void:
	_push_left = maxf(_push_left - delta, 0.0)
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
	if _buffer_left > 0.0 and _coyote_left > 0.0:
		velocity.y = jump_velocity()
		_buffer_left = 0.0
		_coyote_left = 0.0
		_is_jumping = true
		jumped.emit()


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
	if dir.length() > 0.1:
		var target_angle := atan2(-dir.x, -dir.z)
		model.rotation.y = lerp_angle(model.rotation.y, target_angle, minf(turn_speed * delta, 1.0))


func _check_landing(fall_speed: float) -> void:
	var on_floor := is_on_floor()
	if on_floor and not _was_on_floor:
		landed.emit(maxf(fall_speed, 0.0))
	_was_on_floor = on_floor


## Coloca a Lia en un punto y mirando hacia un angulo, sin velocidad.
func teleport(point: Vector3, facing_yaw: float = 0.0) -> void:
	global_position = point
	velocity = Vector3.ZERO
	model.rotation.y = facing_yaw
	camera_rig.snap_behind(facing_yaw)
