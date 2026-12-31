class_name CameraRig
extends Node3D
## Camara orbital en tercera persona. Sigue a un objetivo con suavizado, gira
## con el raton (capturado) o el stick derecho, hace zoom con la rueda y usa un
## SpringArm3D para acercarse cuando una pared queda entre la camara y Lia.
##
## Se usa con top_level = true para no heredar la rotacion del personaje.

@export_group("Seguimiento")
## Altura del punto que mira la camara, sobre los pies del objetivo.
@export var target_height: float = 1.5
@export var follow_smoothing: float = 14.0

@export_group("Rotacion")
@export var mouse_sensitivity: float = 0.0025
@export var stick_speed: float = 2.6
@export var invert_y: bool = false
@export var min_pitch_deg: float = -65.0
@export var max_pitch_deg: float = 25.0

@export_group("Zoom")
@export var distance: float = 5.0
@export var min_distance: float = 2.5
@export var max_distance: float = 8.0
@export var zoom_step: float = 0.5
@export var zoom_smoothing: float = 10.0

var _target: Node3D
var _target_distance: float

@onready var _yaw_node: Node3D = $Yaw
@onready var _pitch_node: Node3D = $Yaw/Pitch
@onready var spring_arm: SpringArm3D = $Yaw/Pitch/SpringArm3D
@onready var camera: Camera3D = $Yaw/Pitch/SpringArm3D/Camera3D


func _ready() -> void:
	top_level = true
	_target_distance = distance
	spring_arm.spring_length = distance
	_pitch_node.rotation.x = deg_to_rad(-15.0)


## Empieza a seguir a un objetivo. Si es un cuerpo fisico, el brazo lo ignora.
func follow(target: Node3D) -> void:
	_target = target
	if target is CollisionObject3D:
		spring_arm.add_excluded_object((target as CollisionObject3D).get_rid())
	global_position = _focus_point()


func yaw() -> float:
	return _yaw_node.rotation.y


func pitch() -> float:
	return _pitch_node.rotation.x


## Coloca la camara detras del objetivo, mirando hacia facing_yaw.
func snap_behind(facing_yaw: float) -> void:
	_yaw_node.rotation.y = facing_yaw
	if _target:
		global_position = _focus_point()


func rotate_view(delta_yaw: float, delta_pitch: float) -> void:
	_yaw_node.rotation.y = wrapf(_yaw_node.rotation.y + delta_yaw, -PI, PI)
	var pitch_value := _pitch_node.rotation.x + delta_pitch
	_pitch_node.rotation.x = clampf(pitch_value, deg_to_rad(min_pitch_deg), deg_to_rad(max_pitch_deg))


func zoom(steps: float) -> void:
	_target_distance = clampf(_target_distance + steps * zoom_step, min_distance, max_distance)


func target_distance() -> float:
	return _target_distance


func _focus_point() -> Vector3:
	return _target.global_position + Vector3.UP * target_height


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var motion := (event as InputEventMouseMotion).relative
		var k := mouse_sensitivity * _user_sensitivity()
		rotate_view(_x_sign() * motion.x * k, _y_sign() * motion.y * k)
	elif event is InputEventMouseButton and event.pressed:
		var button := (event as InputEventMouseButton).button_index
		if button == MOUSE_BUTTON_WHEEL_UP:
			zoom(-1.0)
		elif button == MOUSE_BUTTON_WHEEL_DOWN:
			zoom(1.0)
		elif button == MOUSE_BUTTON_LEFT and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


## Opciones del jugador (sensibilidad e invertir ejes).
func _user_sensitivity() -> float:
	return float(Game.settings().sensitivity)


func _x_sign() -> float:
	return 1.0 if Game.settings().invert_x else -1.0


func _y_sign() -> float:
	return 1.0 if (invert_y != bool(Game.settings().invert_y)) else -1.0


func _process(delta: float) -> void:
	var stick := Input.get_vector("camera_left", "camera_right", "camera_up", "camera_down")
	if stick.length() > 0.0:
		var k := stick_speed * _user_sensitivity() * delta
		rotate_view(_x_sign() * stick.x * k, _y_sign() * stick.y * k)
	spring_arm.spring_length = lerpf(spring_arm.spring_length, _target_distance, minf(zoom_smoothing * delta, 1.0))
	if _target:
		var weight := minf(follow_smoothing * delta, 1.0)
		global_position = global_position.lerp(_focus_point(), weight)
