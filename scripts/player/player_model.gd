extends Node3D
## Lia: el personaje animado (CharacterModel) con su ropa de exploradora,
## bufanda y mochila, y el velero plegable. Traduce el estado del jugador
## (suelo, aire, nado, trepar, planear) a la animacion, marca el aterrizaje,
## inclina el cuerpo en las curvas, mira hacia lo que tiene enfrente para
## interactuar y lleva la linterna en la mano derecha (al nadar, trepar o
## planear la cuelga del cinturon).

## Ropa y colores de Lia.
const LOOK := {
	"body": "female",
	"shirt": Color(0.83, 0.56, 0.27),
	"pants": Color(0.22, 0.27, 0.34),
	"shoes": Color(0.36, 0.24, 0.16),
	"skin": Color(0.87, 0.68, 0.53),
	"hair": Color(0.25, 0.16, 0.11),
	"scarf": Color(0.72, 0.24, 0.22),
	"backpack": true,
	"long_sleeves": true,
}
## Velocidades de caida desde las que el aterrizaje se nota en el cuerpo.
@export var soft_land_speed: float = 4.0
@export var hard_land_speed: float = 13.0

var glider: Node3D
var character: CharacterModel
## Lo activa la isla mientras Lia conversa.
var talking: bool = false
## Punto que Lia mira por encima de todo (en cinematicas), o null.
var look_override: Variant = null

var _player: Player
var _hand_mount: Node3D
var _belt_mount: Node3D
var _last_yaw: float = 0.0
var _last_speed: float = 0.0
var _lean_side: float = 0.0
var _lean_forward: float = 0.0
var _look_weight: float = 0.0

@onready var _body: Node3D = $Body
@onready var _lantern: Node3D = $Body/Lantern


func _ready() -> void:
	_player = owner as Player
	character = CharacterModel.new()
	character.name = "Lia"
	_body.add_child(character)
	character.setup(LOOK)
	# La linterna va en la mano derecha, colgando un poco por debajo del
	# puno; cuando las manos estan ocupadas, del cinturon.
	_hand_mount = Node3D.new()
	_hand_mount.name = "LanternMount"
	var hand := character.skeleton.get_bone_global_rest(character.skeleton.find_bone("RightHand")).origin
	character.attach("RightHand", _hand_mount, Transform3D(Basis(), hand + Vector3(0.0, -0.02, 0.03)))
	var hips := character.skeleton.get_bone_global_rest(character.skeleton.find_bone("Hips")).origin
	var right_leg := character.skeleton.get_bone_global_rest(character.skeleton.find_bone("RightUpperLeg")).origin
	_belt_mount = Node3D.new()
	_belt_mount.name = "BeltMount"
	character.attach("Hips", _belt_mount, Transform3D(Basis(), Vector3(right_leg.x * 1.55, hips.y + 0.02, -0.04)))
	if _player:
		var interactor := _player.get_node_or_null("Interactor") as Interactor
		if interactor:
			interactor.used.connect(_on_used)
		_player.jumped.connect(_on_jumped)
		_player.landed.connect(_on_landed)
	_build_glider()


func _process(delta: float) -> void:
	if _player == null or character == null:
		return
	glider.visible = _player.is_gliding()
	character.speed = _player.horizontal_speed()
	character.vertical_speed = _player.velocity.y
	var hands_free := true
	match _player.mode:
		Player.Mode.SWIM:
			character.set_state(CharacterModel.State.SWIM)
			hands_free = false
		Player.Mode.CLIMB:
			character.effort = 1.0 if _player.velocity.length() > 0.5 else 0.0
			character.set_state(CharacterModel.State.CLIMB)
			hands_free = false
		Player.Mode.GLIDE:
			character.set_state(CharacterModel.State.GLIDE)
			hands_free = false
		_:
			if talking:
				character.set_state(CharacterModel.State.TALK)
			elif _player.is_on_floor():
				character.set_state(CharacterModel.State.GROUND)
			else:
				character.set_state(CharacterModel.State.AIR)
	_update_lean(delta)
	_update_look(delta)
	var mount := _hand_mount if hands_free else _belt_mount
	if is_instance_valid(_lantern) and mount:
		# La linterna cuelga derecha, siempre vertical.
		_lantern.global_position = mount.global_position + Vector3.DOWN * 0.16
	if glider.visible:
		# La barra del velero queda entre las manos.
		var hands := (character.bone_global_transform("LeftHand").origin + character.bone_global_transform("RightHand").origin) * 0.5
		glider.global_position = hands + Vector3.UP * 0.12


## Inclinacion en las curvas y al arrancar o frenar.
func _update_lean(delta: float) -> void:
	var yaw := _player.model.rotation.y
	var turn := angle_difference(_last_yaw, yaw) / maxf(delta, 0.001)
	_last_yaw = yaw
	var sp := _player.horizontal_speed()
	var accel := (sp - _last_speed) / maxf(delta, 0.001)
	_last_speed = sp
	var grounded := _player.mode == Player.Mode.GROUND and _player.is_on_floor()
	var ratio := clampf(sp / _player.sprint_speed, 0.0, 1.0)
	var target_side := clampf(-turn * 0.06 * ratio, -0.28, 0.28) if grounded else 0.0
	var target_forward := (clampf(accel * 0.012, -0.12, 0.14) + 0.06 * ratio) if grounded else 0.0
	_lean_side = lerpf(_lean_side, target_side, minf(delta * 6.0, 1.0))
	_lean_forward = lerpf(_lean_forward, target_forward, minf(delta * 5.0, 1.0))
	character.poser.lean_side = _lean_side
	character.poser.lean_forward = _lean_forward


## Lia mira hacia la persona u objeto con el que puede interactuar.
func _update_look(delta: float) -> void:
	var interactor := _player.get_node_or_null("Interactor") as Interactor
	var target: Node3D = interactor.focused if interactor and interactor.focused else null
	var want := 1.0 if (target or look_override != null) and _player.mode == Player.Mode.GROUND else 0.0
	_look_weight = move_toward(_look_weight, want, delta * 2.5)
	if look_override != null:
		character.poser.look_target = look_override
	elif target:
		character.poser.look_target = target.global_position + Vector3.UP * 0.5
	character.poser.look_weight = _look_weight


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


## Al usar algo, Lia se gira hacia eso y lo toca o lo recoge. Para hablar no
## hace falta: de eso se encarga la conversacion.
func _on_used(target: Interactable) -> void:
	if character == null or _player.mode != Player.Mode.GROUND:
		return
	var owner_node := target.get_parent()
	if owner_node is Npc or owner_node is Kiko:
		return
	var to := target.global_position - _player.global_position
	if Vector2(to.x, to.z).length() > 0.2:
		_player.model.rotation.y = atan2(-to.x, -to.z)
	var low := target.global_position.y < _player.global_position.y + 0.7
	character.play_action("PickUp_Table" if owner_node is Pickup or low else "Interact")


func _on_jumped() -> void:
	# El despegue ya se ve en la pose de subida; no hace falta otra accion.
	pass


func _on_landed(fall_speed: float) -> void:
	if character == null or _player.mode != Player.Mode.GROUND:
		return
	if fall_speed >= hard_land_speed:
		character.play_action("veralta/Land_Hard")
	elif fall_speed >= soft_land_speed:
		character.play_action("veralta/Land_Soft")
