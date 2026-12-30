extends Node3D
## Animacion procedural del modelo provisional de Lia, sin esqueleto:
## balanceo al caminar, inclinacion al acelerar, estiramiento al saltar y
## aplastamiento al caer. Tambien las posturas de nadar, escalar y planear,
## y el velero plegable. Se reemplaza por animaciones reales en la Fase 10.

@export var bob_height: float = 0.06
@export var bob_frequency: float = 2.2
@export var lean_angle_deg: float = 8.0
@export var land_squash_speed: float = 6.0

var glider: Node3D

var _player: Player
var _step_phase: float = 0.0
var _squash_tween: Tween

@onready var _body: Node3D = $Body
@onready var _arm_left: Node3D = $Body/ArmLeft
@onready var _arm_right: Node3D = $Body/ArmRight
@onready var _arm_left_rest: Vector3 = _arm_left.rotation
@onready var _arm_right_rest: Vector3 = _arm_right.rotation
## Hombros: los brazos giran desde ahi, no desde su centro.
const ARM_HALF: float = 0.25
var _shoulder_left: Vector3
var _shoulder_right: Vector3


func _ready() -> void:
	_player = owner as Player
	if _player:
		_player.jumped.connect(_on_jumped)
		_player.landed.connect(_on_landed)
	_shoulder_left = _arm_left.position - Basis.from_euler(_arm_left_rest) * Vector3(0, -ARM_HALF, 0)
	_shoulder_right = _arm_right.position - Basis.from_euler(_arm_right_rest) * Vector3(0, -ARM_HALF, 0)
	_build_glider()


func _process(delta: float) -> void:
	if _player == null:
		return
	var k := minf(delta * 10.0, 1.0)
	glider.visible = _player.is_gliding()
	match _player.mode:
		Player.Mode.SWIM:
			_pose_swim(delta, k)
		Player.Mode.CLIMB:
			_pose_climb(delta, k)
		Player.Mode.GLIDE:
			_pose_glide(k)
		_:
			_pose_ground(delta)


func _pose_ground(delta: float) -> void:
	var speed := _player.horizontal_speed()
	var ratio := clampf(speed / _player.sprint_speed, 0.0, 1.0)
	var grounded := _player.is_on_floor()
	if grounded and speed > 0.3:
		_step_phase += delta * bob_frequency * TAU * (0.6 + ratio)
	else:
		_step_phase = lerpf(_step_phase, roundf(_step_phase / PI) * PI, minf(delta * 8.0, 1.0))
	var bob := absf(sin(_step_phase)) * bob_height * (0.5 + ratio) if grounded else 0.0
	_body.position.y = lerpf(_body.position.y, bob, minf(delta * 20.0, 1.0))
	_body.position.z = lerpf(_body.position.z, 0.0, minf(delta * 10.0, 1.0))
	var lean := deg_to_rad(lean_angle_deg) * ratio if grounded else 0.0
	_body.rotation.x = lerpf(_body.rotation.x, -lean, minf(delta * 8.0, 1.0))
	_body.rotation.z = sin(_step_phase) * deg_to_rad(2.5) * ratio
	_arms_toward(_arm_left_rest, _arm_right_rest, minf(delta * 10.0, 1.0))


func _pose_swim(delta: float, k: float) -> void:
	var ratio := clampf(_player.horizontal_speed() / _player.swim_sprint_speed, 0.0, 1.0)
	_step_phase += delta * TAU * (0.5 + ratio)
	# Casi acostada, con el pecho en la superficie y brazadas alternas.
	_body.rotation.x = lerpf(_body.rotation.x, -1.15, k)
	_body.rotation.z = sin(_step_phase) * 0.12
	_body.position.y = lerpf(_body.position.y, 0.95 + sin(_step_phase * 2.0) * 0.03, k)
	_body.position.z = lerpf(_body.position.z, 0.6, k)
	var stroke := sin(_step_phase) * 1.3 * (0.3 + ratio)
	_arms_toward(_arm_left_rest + Vector3(1.6 + stroke, 0, 0), _arm_right_rest + Vector3(1.6 - stroke, 0, 0), k)


func _pose_climb(delta: float, k: float) -> void:
	var moving := _player.velocity.length() > 0.5
	if moving:
		_step_phase += delta * TAU * 1.4
	var reach := sin(_step_phase) * 0.5
	_body.rotation.x = lerpf(_body.rotation.x, -0.12, k)
	_body.rotation.z = lerpf(_body.rotation.z, 0.0, k)
	_body.position.y = lerpf(_body.position.y, 0.0, k)
	_body.position.z = lerpf(_body.position.z, 0.0, k)
	_arms_toward(_arm_left_rest + Vector3(2.6 + reach, 0, 0), _arm_right_rest + Vector3(2.6 - reach, 0, 0), k)


func _pose_glide(k: float) -> void:
	_body.rotation.x = lerpf(_body.rotation.x, -0.3, k)
	_body.rotation.z = lerpf(_body.rotation.z, 0.0, k)
	_body.position.y = lerpf(_body.position.y, 0.0, k)
	_body.position.z = lerpf(_body.position.z, 0.0, k)
	# Brazos arriba, agarrando la barra del velero.
	_arms_toward(_arm_left_rest + Vector3(2.9, 0, 0.25), _arm_right_rest + Vector3(2.9, 0, -0.25), k)
	glider.rotation.z = sin(Time.get_ticks_msec() * 0.002) * 0.05


func _arms_toward(left: Vector3, right: Vector3, k: float) -> void:
	_arm_left.rotation = _arm_left.rotation.lerp(left, k)
	_arm_right.rotation = _arm_right.rotation.lerp(right, k)
	_arm_left.position = _shoulder_left + Basis.from_euler(_arm_left.rotation) * Vector3(0, -ARM_HALF, 0)
	_arm_right.position = _shoulder_right + Basis.from_euler(_arm_right.rotation) * Vector3(0, -ARM_HALF, 0)


## Velero plegable: una vela triangular de tela sobre una barra.
func _build_glider() -> void:
	glider = Node3D.new()
	glider.name = "Glider"
	glider.position = Vector3(0, 2.35, 0.05)
	glider.visible = false
	add_child(glider)
	var cloth := StandardMaterial3D.new()
	cloth.albedo_color = Color(0.86, 0.36, 0.24)
	cloth.cull_mode = BaseMaterial3D.CULL_DISABLED
	var trim := StandardMaterial3D.new()
	trim.albedo_color = Color(0.36, 0.25, 0.16)
	var sail := ArrayMesh.new()
	var verts := PackedVector3Array([Vector3(-1.9, 0, 0.5), Vector3(1.9, 0, 0.5), Vector3(0, 0.25, -1.3)])
	var normals := PackedVector3Array([Vector3.UP, Vector3.UP, Vector3.UP])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	sail.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var sail_node := MeshInstance3D.new()
	sail_node.mesh = sail
	sail_node.material_override = cloth
	glider.add_child(sail_node)
	var bar := MeshInstance3D.new()
	var bar_mesh := CylinderMesh.new()
	bar_mesh.top_radius = 0.03
	bar_mesh.bottom_radius = 0.03
	bar_mesh.height = 3.8
	bar.mesh = bar_mesh
	bar.material_override = trim
	bar.rotation.z = PI / 2.0
	bar.position = Vector3(0, -0.02, 0.5)
	glider.add_child(bar)
	for side in [-1.0, 1.0]:
		var strut := MeshInstance3D.new()
		var strut_mesh := CylinderMesh.new()
		strut_mesh.top_radius = 0.015
		strut_mesh.bottom_radius = 0.015
		strut_mesh.height = 0.9
		strut.mesh = strut_mesh
		strut.material_override = trim
		strut.position = Vector3(0.25 * side, -0.45, 0.3)
		glider.add_child(strut)


func _on_jumped() -> void:
	_play_squash(Vector3(0.88, 1.14, 0.88), 0.08)


func _on_landed(fall_speed: float) -> void:
	if fall_speed < land_squash_speed:
		return
	var amount := clampf((fall_speed - land_squash_speed) / 14.0, 0.0, 1.0)
	_play_squash(Vector3(1.0 + 0.18 * amount, 1.0 - 0.22 * amount, 1.0 + 0.18 * amount), 0.06)


func _play_squash(peak: Vector3, time_in: float) -> void:
	if _squash_tween and _squash_tween.is_valid():
		_squash_tween.kill()
	_squash_tween = create_tween()
	_squash_tween.tween_property(self, "scale", peak, time_in).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_squash_tween.tween_property(self, "scale", Vector3.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
