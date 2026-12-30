class_name Kiko
extends CharacterBody3D
## Kiko, el guardian de piedra. Empieza dormido junto al mirador del bosque;
## al despertarlo sigue a Lia dando saltitos, se adelanta a mirarla de frente
## cuando ella se detiene y avisa con un "!" cuando hay un lugar de los
## antiguos cerca que todavia no esta en el mapa. Si se queda muy atras,
## reaparece junto a ella. No habla: pita y brilla.

signal woke_up
signal talk_requested(kiko: Kiko)

const FOLLOW_DISTANCE: float = 2.2
const WALK_SPEED: float = 4.2
const RUN_SPEED: float = 8.5
const TELEPORT_DISTANCE: float = 28.0
const GRAVITY: float = 24.0
const HINT_DISTANCE: float = 45.0

var player: Player
var map_data: MapData
var is_awake: bool = false
## Id del lugar que Kiko esta senalando, o vacio.
var pointing_at: String = ""
## Donde Lia le pidio que se quede (una placa de un mirador), o null.
var hold_point: Variant = null

var _body: Node3D
var _eye_material: StandardMaterial3D
var _hint: Label3D
var _interactable: Interactable
var _hop: float = 0.0
var _stuck_time: float = 0.0


func _ready() -> void:
	collision_layer = 8
	collision_mask = 1
	var shape := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 0.3
	shape.shape = sphere
	shape.position = Vector3(0, 0.3, 0)
	add_child(shape)
	_build_visual()
	_interactable = Interactable.new()
	_interactable.prompt = "Examinar la estatua"
	_interactable.radius = 2.2
	_interactable.position = Vector3(0, 0.4, 0)
	_interactable.interacted.connect(func(_by: Player) -> void: talk_requested.emit(self))
	add_child(_interactable)
	_apply_state()


func wake() -> void:
	if is_awake:
		return
	is_awake = true
	_apply_state()
	woke_up.emit()


## Aparece de un salto junto a Lia (detras y a su izquierda).
func catch_up() -> void:
	hold_point = null
	if player == null:
		return
	var yaw := player.model.rotation.y
	var back := Vector3(sin(yaw), 0.0, cos(yaw))
	var left := Vector3(-cos(yaw), 0.0, sin(yaw))
	var p := player.global_position + back * 1.6 + left * 0.9
	p.y = maxf(IslandData.height_at(p.x, p.z), player.global_position.y) + 0.3
	global_position = p
	velocity = Vector3.ZERO


## Lia le pide que se quede quieto en un punto (por ejemplo, una placa).
func hold_at(point: Vector3) -> void:
	hold_point = point
	# Si queda lejos o en otra altura, llega de un salto.
	if global_position.distance_to(point) > 5.0:
		global_position = point + Vector3.UP * 0.3
		velocity = Vector3.ZERO


## Vuelve a seguir a Lia.
func release() -> void:
	hold_point = null


func _apply_state() -> void:
	if _eye_material:
		_eye_material.emission_energy_multiplier = 3.2 if is_awake else 0.15
	if _interactable:
		_interactable.prompt = "Hablar con Kiko" if is_awake else "Examinar la estatua"


func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	if not is_awake or player == null:
		velocity.x = 0.0
		velocity.z = 0.0
		move_and_slide()
		return
	if hold_point != null:
		_physics_hold(delta)
		return
	var to := player.global_position - global_position
	to.y = 0.0
	var dist := to.length()
	if dist > TELEPORT_DISTANCE:
		catch_up()
		return
	var moving := false
	if dist > FOLLOW_DISTANCE:
		var speed := RUN_SPEED if dist > 7.0 else WALK_SPEED
		var dir := to / dist
		velocity.x = dir.x * speed
		velocity.z = dir.z * speed
		moving = true
		# Salta solo por obstaculos bajos, como Lia.
		if is_on_floor() and is_on_wall():
			velocity.y = 6.5
		_stuck_time = _stuck_time + delta if get_real_velocity().length() < 0.5 else 0.0
		if _stuck_time > 2.5:
			_stuck_time = 0.0
			catch_up()
	else:
		velocity.x = move_toward(velocity.x, 0.0, 20.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, 20.0 * delta)
	if dist > 0.1:
		var yaw := atan2(-to.x, -to.z)
		_body.rotation.y = lerp_angle(_body.rotation.y, yaw, minf(delta * 8.0, 1.0))
	move_and_slide()
	_animate(delta, moving)
	_update_hint()


func _physics_hold(delta: float) -> void:
	var target: Vector3 = hold_point
	var to := target - global_position
	to.y = 0.0
	var dist := to.length()
	var moving := dist > 0.3
	if moving:
		var dir := to / dist
		velocity.x = dir.x * WALK_SPEED
		velocity.z = dir.z * WALK_SPEED
		if is_on_floor() and is_on_wall():
			velocity.y = 6.5
		_stuck_time = _stuck_time + delta if get_real_velocity().length() < 0.5 else 0.0
		if _stuck_time > 1.5:
			_stuck_time = 0.0
			global_position = target + Vector3.UP * 0.3
	else:
		velocity.x = 0.0
		velocity.z = 0.0
	if player:
		var look := player.global_position - global_position
		_body.rotation.y = lerp_angle(_body.rotation.y, atan2(-look.x, -look.z), minf(delta * 6.0, 1.0))
	move_and_slide()
	_animate(delta, moving)
	_hint.visible = false


## Busca un lugar de los antiguos cercano que no este dibujado en el mapa.
func _update_hint() -> void:
	pointing_at = ""
	if map_data == null:
		_hint.visible = false
		return
	for id in IslandData.LANDMARKS:
		if not (id.begins_with("lookout") or id == "heart"):
			continue
		var p: Vector2 = IslandData.LANDMARKS[id]
		if map_data.is_revealed(p.x, p.y):
			continue
		if Vector2(global_position.x, global_position.z).distance_to(p) < HINT_DISTANCE:
			pointing_at = id
			break
	_hint.visible = pointing_at != ""


func _animate(delta: float, moving: bool) -> void:
	if moving and is_on_floor():
		_hop += delta * 14.0
	_body.position.y = absf(sin(_hop)) * 0.12 if moving else lerpf(_body.position.y, 0.0, minf(delta * 10.0, 1.0))
	_hint.position.y = 1.15 + sin(Time.get_ticks_msec() * 0.006) * 0.05


func _build_visual() -> void:
	_body = Node3D.new()
	_body.name = "Body"
	add_child(_body)
	var stone := StandardMaterial3D.new()
	stone.albedo_color = Color(0.56, 0.55, 0.52)
	stone.roughness = 1.0
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.4, 0.39, 0.37)
	dark.roughness = 1.0
	_eye_material = StandardMaterial3D.new()
	_eye_material.albedo_color = Color(0.5, 0.95, 0.95)
	_eye_material.emission_enabled = true
	_eye_material.emission = Color(0.35, 0.95, 1.0)
	_body.add_child(_mesh(_cyl(0.26, 0.3, 0.36, 6), stone, Vector3(0, 0.3, 0)))
	_body.add_child(_mesh(_cyl(0.3, 0.27, 0.08, 6), dark, Vector3(0, 0.5, 0)))
	_body.add_child(_mesh(_cyl(0.2, 0.22, 0.26, 6), stone, Vector3(0, 0.66, 0)))
	_body.add_child(_mesh(_cyl(0.05, 0.05, 0.16, 6), dark, Vector3(0, 0.86, 0)))
	var eye := SphereMesh.new()
	eye.radius = 0.07
	eye.height = 0.14
	eye.radial_segments = 8
	eye.rings = 4
	_body.add_child(_mesh(eye, _eye_material, Vector3(0, 0.67, -0.19)))
	for x in [-0.14, 0.14]:
		_body.add_child(_mesh(_cyl(0.06, 0.07, 0.14, 5), dark, Vector3(x, 0.07, 0)))
	_hint = Label3D.new()
	_hint.text = "!"
	_hint.font_size = 96
	_hint.outline_size = 18
	_hint.modulate = Color(0.55, 1.0, 1.0)
	_hint.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_hint.no_depth_test = true
	_hint.pixel_size = 0.004
	_hint.position = Vector3(0, 1.15, 0)
	_hint.visible = false
	add_child(_hint)


func _mesh(m: PrimitiveMesh, mat: Material, pos: Vector3) -> MeshInstance3D:
	m.material = mat
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.position = pos
	return mi


func _cyl(bottom: float, top: float, height: float, sides: int) -> CylinderMesh:
	var m := CylinderMesh.new()
	m.bottom_radius = bottom
	m.top_radius = top
	m.height = height
	m.radial_segments = sides
	m.rings = 1
	return m
