extends Node3D
## Lia: el personaje animado (CharacterModel) con su ropa de exploradora,
## bufanda y mochila, y el velero plegable. Traduce el estado del jugador
## (suelo, aire, nado, trepar, planear) a la animacion, dispara el impulso del
## salto y el aterrizaje, y lleva la linterna colgada de la cadera.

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
## Velocidad de caida desde la que el aterrizaje se nota en el cuerpo.
@export var land_anim_speed: float = 9.0

var glider: Node3D
var character: CharacterModel
## Lo activa la isla mientras Lia conversa.
var talking: bool = false

var _player: Player
var _lantern_mount: Node3D

@onready var _body: Node3D = $Body
@onready var _lantern: Node3D = $Body/Lantern


func _ready() -> void:
	_player = owner as Player
	character = CharacterModel.new()
	character.name = "Lia"
	_body.add_child(character)
	character.setup(LOOK)
	# La linterna cuelga del lado derecho de la cadera.
	var hips := character.skeleton.get_bone_global_rest(character.skeleton.find_bone("Hips")).origin
	var right_leg := character.skeleton.get_bone_global_rest(character.skeleton.find_bone("RightUpperLeg")).origin
	_lantern_mount = Node3D.new()
	_lantern_mount.name = "LanternMount"
	character.attach("Hips", _lantern_mount, Transform3D(Basis(), Vector3(right_leg.x * 2.4, hips.y - 0.18, 0.02)))
	if _player:
		_player.jumped.connect(_on_jumped)
		_player.landed.connect(_on_landed)
	_build_glider()


func _process(_delta: float) -> void:
	if _player == null or character == null:
		return
	glider.visible = _player.is_gliding()
	character.speed = _player.horizontal_speed()
	match _player.mode:
		Player.Mode.SWIM:
			character.set_state(CharacterModel.State.SWIM)
		Player.Mode.CLIMB:
			character.effort = 1.0 if _player.velocity.length() > 0.5 else 0.0
			character.set_state(CharacterModel.State.CLIMB)
		Player.Mode.GLIDE:
			character.set_state(CharacterModel.State.GLIDE)
		_:
			if talking:
				character.set_state(CharacterModel.State.TALK)
			elif _player.is_on_floor():
				character.set_state(CharacterModel.State.GROUND)
			else:
				character.set_state(CharacterModel.State.AIR)
	if _lantern_mount and is_instance_valid(_lantern):
		_lantern.global_position = _lantern_mount.global_position
	if glider.visible:
		# La barra del velero queda entre las manos.
		var hands := (character.bone_global_transform("LeftHand").origin + character.bone_global_transform("RightHand").origin) * 0.5
		glider.global_position = hands + Vector3.UP * 0.12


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
	if character:
		character.play_action("Jump_Start")


func _on_landed(fall_speed: float) -> void:
	if character and fall_speed >= land_anim_speed and _player.mode == Player.Mode.GROUND:
		character.play_action("Jump_Land")
