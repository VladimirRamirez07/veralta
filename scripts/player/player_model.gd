extends Node3D
## Animacion procedural del modelo provisional de Lia, sin esqueleto:
## balanceo al caminar, inclinacion al acelerar, estiramiento al saltar y
## aplastamiento al caer. Se reemplaza por animaciones reales en la Fase 10.

@export var bob_height: float = 0.06
@export var bob_frequency: float = 2.2
@export var lean_angle_deg: float = 8.0
@export var land_squash_speed: float = 6.0

var _player: Player
var _step_phase: float = 0.0
var _squash_tween: Tween

@onready var _body: Node3D = $Body


func _ready() -> void:
	_player = owner as Player
	if _player:
		_player.jumped.connect(_on_jumped)
		_player.landed.connect(_on_landed)


func _process(delta: float) -> void:
	if _player == null:
		return
	var speed := _player.horizontal_speed()
	var ratio := clampf(speed / _player.sprint_speed, 0.0, 1.0)
	var grounded := _player.is_on_floor()
	if grounded and speed > 0.3:
		_step_phase += delta * bob_frequency * TAU * (0.6 + ratio)
	else:
		_step_phase = lerpf(_step_phase, roundf(_step_phase / PI) * PI, minf(delta * 8.0, 1.0))
	var bob := absf(sin(_step_phase)) * bob_height * (0.5 + ratio) if grounded else 0.0
	_body.position.y = lerpf(_body.position.y, bob, minf(delta * 20.0, 1.0))
	var lean := deg_to_rad(lean_angle_deg) * ratio if grounded else 0.0
	_body.rotation.x = lerpf(_body.rotation.x, -lean, minf(delta * 8.0, 1.0))
	_body.rotation.z = sin(_step_phase) * deg_to_rad(2.5) * ratio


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
