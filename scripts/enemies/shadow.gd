class_name MistShadow
extends Node3D
## Sombra de bruma. No es un enemigo con vida: flota hacia Lia dentro de la
## bruma y, si la toca, la empuja de vuelta hacia lo que ya esta en el mapa.
## La luz de la linterna la disuelve, y fuera de la bruma se desvanece sola.

signal pushed_player
signal dissolved

const SPEED: float = 2.8
const TOUCH_DISTANCE: float = 1.3
const PUSH_STRENGTH: float = 9.0
const PUSH_LIFT: float = 3.0
const TOUCH_COOLDOWN: float = 1.2
const DISSOLVE_TIME: float = 0.5

var player: Player
var mist: Mist
## Funcion que devuelve hacia donde empujar a Lia (un punto ya mapeado).
var safe_point: Callable

var is_dissolving: bool = false
var _cooldown: float = 0.0
var _bob: float = 0.0
var _body_material: StandardMaterial3D


func _ready() -> void:
	_bob = randf() * TAU
	_build_visual()


func _process(delta: float) -> void:
	if is_dissolving or player == null:
		return
	_cooldown = maxf(_cooldown - delta, 0.0)
	# Se disuelve con la luz de la linterna o si queda fuera de la bruma.
	if mist and (mist.lit_by_lantern(global_position) or not mist.is_in_mist(global_position)):
		dissolve()
		return
	var target := player.global_position
	var to_player := Vector3(target.x - global_position.x, 0.0, target.z - global_position.z)
	var dist := to_player.length()
	if dist > 0.01:
		var step := to_player.normalized() * minf(SPEED * delta, dist)
		global_position += step
		# Al llegar encima de Lia, ya no hay hacia donde mirar.
		if dist - step.length() > 0.05:
			look_at(Vector3(target.x, global_position.y, target.z), Vector3.UP)
	_bob += delta * 2.4
	var ground := IslandData.height_at(global_position.x, global_position.z)
	global_position.y = ground + 0.9 + sin(_bob) * 0.15
	if dist < TOUCH_DISTANCE and _cooldown <= 0.0:
		_push()


func _push() -> void:
	_cooldown = TOUCH_COOLDOWN
	var from := player.global_position
	var toward: Vector3 = safe_point.call() if safe_point.is_valid() else global_position
	var dir := Vector3(toward.x - from.x, 0.0, toward.z - from.z)
	if dir.length() < 0.1:
		dir = from - global_position
		dir.y = 0.0
	player.apply_push(dir.normalized() * PUSH_STRENGTH + Vector3.UP * PUSH_LIFT)
	pushed_player.emit()


func dissolve() -> void:
	if is_dissolving:
		return
	is_dissolving = true
	var tween := create_tween().set_parallel(true)
	tween.tween_property(self, "scale", Vector3(1.6, 0.2, 1.6), DISSOLVE_TIME)
	tween.tween_property(_body_material, "albedo_color:a", 0.0, DISSOLVE_TIME)
	tween.chain().tween_callback(func() -> void:
		dissolved.emit()
		queue_free())


func _build_visual() -> void:
	_body_material = StandardMaterial3D.new()
	_body_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_body_material.albedo_color = Color(0.06, 0.07, 0.1, 0.82)
	_body_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var body := MeshInstance3D.new()
	var capsule := CapsuleMesh.new()
	capsule.radius = 0.45
	capsule.height = 1.7
	capsule.radial_segments = 8
	capsule.rings = 3
	capsule.material = _body_material
	body.mesh = capsule
	body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(body)
	var eye_material := StandardMaterial3D.new()
	eye_material.albedo_color = Color(0.75, 0.88, 1.0)
	eye_material.emission_enabled = true
	eye_material.emission = Color(0.6, 0.8, 1.0)
	eye_material.emission_energy_multiplier = 3.0
	for x in [-0.14, 0.14]:
		var eye := MeshInstance3D.new()
		var sphere := SphereMesh.new()
		sphere.radius = 0.06
		sphere.height = 0.12
		sphere.radial_segments = 6
		sphere.rings = 3
		sphere.material = eye_material
		eye.mesh = sphere
		eye.position = Vector3(x, 0.45, -0.38)
		add_child(eye)
