class_name CharacterModel
extends Node3D
## Personaje animado de Veralta sobre los cuerpos base de Quaternius (CC0).
## Arma el cuerpo con la ropa y los colores de cada personaje, le pone
## accesorios (sombrero, bufanda, mochila) pegados a los huesos y lo anima
## con un AnimationTree:
##
##   estado (transicion suave): suelo | aire | nado | trepar | planear |
##                              hablar | sentado | trabajando | sentado
##                              hablando
##   suelo: mezcla por velocidad de quieto, caminar, trotar y correr, con la
##          velocidad de la animacion ajustada a la de los pies
##   aire: subiendo o cayendo segun la velocidad vertical
##   accion (de un tiro, encima de todo): saltar, aterrizar, interactuar,
##          recoger
##
## Encima, un CharacterPoser inclina la columna al girar y gira la cabeza
## hacia lo que mira. El modelo mira hacia -Z como el resto del juego.
##
## look: {body ("female"/"male"), shirt, pants, shoes, skin, hair, height,
##        hat (Color o null), apron (Color o null), long_sleeves (bool),
##        scarf (Color o null), backpack (bool)}

enum State { GROUND, AIR, SWIM, CLIMB, GLIDE, TALK, SIT, WORK, SIT_TALK }

const BODIES := {
	"female": "res://assets/characters/human_female.glb",
	"male": "res://assets/characters/human_male.glb",
}
const LIBRARY_PATH := "res://assets/characters/ual_animations.glb"
const STATE_NAMES := ["ground", "air", "swim", "climb", "glide", "talk", "sit", "work", "sit_talk"]
## Andares del suelo: animacion y velocidad real a la que fue hecha (medida
## en la version con root motion de la libreria).
const GAITS := [["Idle", 0.0], ["Walk", 0.97], ["Jog_Fwd", 5.36], ["Sprint", 8.25]]
## Velocidad del juego -> posicion en la mezcla de andares. Caminar se queda
## solo en un tramo amplio; entre tramos se mezclan, y la animacion se acelera
## o frena para que los pies no patinen.
const GAIT_KNOTS := [[0.0, 0.0], [0.6, 1.0], [1.6, 1.0], [4.6, 2.0], [7.5, 3.0]]
const SWIM_AUTHORED: float = 2.17
const CROSSFADE: float = 0.22
## Regiones de ropa por hueso (ver shaders/character_outfit.gdshader).
const REGION_TORSO := ["Spine", "Chest", "UpperChest", "LeftShoulder", "RightShoulder", "LeftUpperArm", "RightUpperArm"]
const REGION_LEGS := ["Hips", "LeftUpperLeg", "RightUpperLeg", "LeftLowerLeg", "RightLowerLeg"]
const REGION_FEET := ["LeftFoot", "RightFoot", "LeftToes", "RightToes"]
const REGION_FOREARM := ["LeftLowerArm", "RightLowerArm"]

static var _library: AnimationLibrary
static var _clips: AnimationLibrary
static var _fabric: NoiseTexture2D

var look: Dictionary = {}
var body_type: String = "female"
var skeleton: Skeleton3D
var animation_player: AnimationPlayer
var animation_tree: AnimationTree
var state: State = State.GROUND
## Velocidad horizontal actual, en m/s.
var speed: float = 0.0
## 0 a 1: que tanto se mueve al trepar o nadar (0 = quieta).
var effort: float = 0.0
## Velocidad vertical (subiendo o cayendo), en m/s.
var vertical_speed: float = 0.0
var poser: CharacterPoser
var _smooth_speed: float = 0.0

var _instance: Node3D
var _body_mesh: MeshInstance3D
var _outfit: ShaderMaterial
var _attachments: Dictionary = {}


func setup(new_look: Dictionary) -> void:
	look = new_look
	body_type = look.get("body", "female" if look.get("long_hair", false) else "male")
	_instance = (load(BODIES[body_type]) as PackedScene).instantiate()
	_instance.name = "Figure"
	# Los cuerpos de Quaternius miran hacia +Z.
	_instance.rotation.y = PI
	var h: float = look.get("height", 1.0)
	_instance.scale = Vector3.ONE * h
	add_child(_instance)
	skeleton = _instance.get_node("Armature/GeneralSkeleton")
	_dress()
	_add_accessories()
	_build_animation()


## Cambia de estado con una transicion suave.
func set_state(new_state: State) -> void:
	if new_state == state and animation_tree.get("parameters/state/current_state") == STATE_NAMES[new_state]:
		return
	state = new_state
	animation_tree.set("parameters/state/transition_request", STATE_NAMES[new_state])


## Animacion del estado "trabajando" (por ejemplo "Fixing_Kneeling").
func set_work_animation(anim_name: String) -> void:
	var node := (animation_tree.tree_root as AnimationNodeBlendTree).get_node("work") as AnimationNodeAnimation
	node.animation = anim_name if anim_name.contains("/") else "ual/" + anim_name


## Accion de un tiro: "Jump_Start", "Jump_Land", "Interact" o "PickUp_Table".
func play_action(action: String) -> void:
	var node := (animation_tree.tree_root as AnimationNodeBlendTree).get_node("action_anim") as AnimationNodeAnimation
	node.animation = action if action.contains("/") else "ual/" + action
	animation_tree.set("parameters/action/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)


func is_playing_action() -> bool:
	return animation_tree.get("parameters/action/active")


func _process(delta: float) -> void:
	if animation_tree == null:
		return
	_smooth_speed = lerpf(_smooth_speed, maxf(speed, 0.0), minf(delta * 9.0, 1.0))
	var s := _smooth_speed
	var gait := gait_position(s)
	animation_tree.set("parameters/locomotion/blend_position", gait)
	var authored := gait_speed(gait)
	var scale_ground := clampf(s / authored, 0.7, 1.6) if s > 0.15 else 1.0
	animation_tree.set("parameters/ground_scale/scale", scale_ground)
	animation_tree.set("parameters/swim/blend_position", clampf(s / 1.2, 0.0, 1.0))
	animation_tree.set("parameters/swim_scale/scale", clampf(s / SWIM_AUTHORED, 0.8, 1.7) if s > 0.3 else 1.0)
	animation_tree.set("parameters/climb_scale/scale", effort)
	animation_tree.set("parameters/air/blend_position", clampf(vertical_speed / 4.0, -1.0, 1.0))


## Posicion en la mezcla de andares (0 quieto, 1 caminar, 2 trotar, 3 correr)
## para una velocidad del juego.
static func gait_position(s: float) -> float:
	for i in range(GAIT_KNOTS.size() - 1):
		var a: Array = GAIT_KNOTS[i]
		var b: Array = GAIT_KNOTS[i + 1]
		if s <= b[0]:
			return lerpf(a[1], b[1], clampf((s - a[0]) / (b[0] - a[0]), 0.0, 1.0))
	return GAIT_KNOTS[GAIT_KNOTS.size() - 1][1]


## Velocidad a la que avanzan los pies en una posicion de la mezcla.
static func gait_speed(g: float) -> float:
	var i := clampi(floori(g), 0, GAITS.size() - 2)
	var t := clampf(g - i, 0.0, 1.0)
	var a: float = GAITS[i][1]
	var b: float = GAITS[i + 1][1]
	# Entre quieto y caminar se usa la velocidad de caminar.
	if i == 0:
		a = b
	return maxf(lerpf(a, b, t), 0.05)


## Pose global (espacio del mundo) de un hueso.
func bone_global_transform(bone: String) -> Transform3D:
	var idx := skeleton.find_bone(bone)
	return skeleton.global_transform * skeleton.get_bone_global_pose(idx)


# --- cuerpo y ropa ----------------------------------------------------------

func _dress() -> void:
	for mi in skeleton.find_children("*", "MeshInstance3D", false, false):
		var mesh_instance := mi as MeshInstance3D
		var n := String(mesh_instance.name).to_lower()
		if n.contains("body"):
			_body_mesh = mesh_instance
			_body_mesh.material_override = _outfit_material(mesh_instance)
		elif n.contains("hair"):
			mesh_instance.material_override = _hair_material(mesh_instance)
		elif n.contains("eyebrow"):
			var mat := (mesh_instance.mesh.surface_get_material(0) as BaseMaterial3D)
			if mat:
				mat = mat.duplicate()
				mat.albedo_color = (look.get("hair", Color(0.2, 0.14, 0.1)) as Color).darkened(0.2)
				mesh_instance.material_override = mat


func _outfit_material(mesh_instance: MeshInstance3D) -> ShaderMaterial:
	var source := mesh_instance.mesh.surface_get_material(0) as BaseMaterial3D
	_outfit = ShaderMaterial.new()
	_outfit.shader = load("res://shaders/character_outfit.gdshader")
	if source:
		_outfit.set_shader_parameter("skin_albedo", source.albedo_texture)
		_outfit.set_shader_parameter("skin_normal", source.normal_texture)
		_outfit.set_shader_parameter("skin_roughness", source.roughness_texture)
	_outfit.set_shader_parameter("fabric_noise", _fabric_noise())
	var skin: Color = look.get("skin", Color(0.85, 0.66, 0.52))
	_outfit.set_shader_parameter("skin_tint", Color(skin.r / 0.85, skin.g / 0.66, skin.b / 0.52))
	_outfit.set_shader_parameter("shirt_color", look.get("shirt", Color(0.8, 0.55, 0.3)))
	_outfit.set_shader_parameter("pants_color", look.get("pants", Color(0.22, 0.27, 0.34)))
	_outfit.set_shader_parameter("shoe_color", look.get("shoes", Color(0.3, 0.2, 0.14)))
	_outfit.set_shader_parameter("long_sleeves", 1.0 if look.get("long_sleeves", true) else 0.0)
	if look.get("apron") != null:
		_outfit.set_shader_parameter("apron", 1.0)
		_outfit.set_shader_parameter("apron_color", look.apron)
	_outfit.set_shader_parameter("model_height", 1.79 if body_type == "male" else 1.73)
	_outfit.set_shader_parameter("bone_region", _bone_regions(mesh_instance))
	return _outfit


## Region de ropa de cada hueso del skin, en el orden de sus binds.
func _bone_regions(mesh_instance: MeshInstance3D) -> PackedInt32Array:
	var regions := PackedInt32Array()
	regions.resize(80)
	var skin := mesh_instance.skin
	var count := skin.get_bind_count() if skin else skeleton.get_bone_count()
	for i in mini(count, 80):
		var bone_name := ""
		if skin:
			var bone := skin.get_bind_bone(i)
			bone_name = skeleton.get_bone_name(bone) if bone >= 0 else String(skin.get_bind_name(i))
		else:
			bone_name = skeleton.get_bone_name(i)
		regions[i] = region_of(bone_name)
	return regions


static func region_of(bone_name: String) -> int:
	if bone_name in REGION_TORSO:
		return 1
	if bone_name in REGION_LEGS:
		return 2
	if bone_name in REGION_FEET:
		return 3
	if bone_name in REGION_FOREARM:
		return 4
	return 0


func _hair_material(mesh_instance: MeshInstance3D) -> ShaderMaterial:
	var source := mesh_instance.mesh.surface_get_material(0) as BaseMaterial3D
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/character_hair.gdshader")
	if source:
		mat.set_shader_parameter("hair_albedo", source.albedo_texture)
		mat.set_shader_parameter("hair_normal", source.normal_texture)
	mat.set_shader_parameter("hair_color", look.get("hair", Color(0.25, 0.16, 0.11)))
	return mat


static func _fabric_noise() -> NoiseTexture2D:
	if _fabric == null:
		var noise := FastNoiseLite.new()
		noise.noise_type = FastNoiseLite.TYPE_CELLULAR
		noise.frequency = 0.08
		noise.seed = 404
		_fabric = NoiseTexture2D.new()
		_fabric.width = 128
		_fabric.height = 128
		_fabric.seamless = true
		_fabric.generate_mipmaps = true
		_fabric.noise = noise
	return _fabric


# --- accesorios -------------------------------------------------------------

## Pega node a un hueso. transform esta en el espacio del modelo en reposo
## (el cuerpo mira hacia +Z), asi es facil ubicar cada pieza.
func attach(bone: String, node: Node3D, model_transform: Transform3D) -> void:
	var idx := skeleton.find_bone(bone)
	if idx < 0:
		return
	var holder: BoneAttachment3D = _attachments.get(bone)
	if holder == null:
		holder = BoneAttachment3D.new()
		holder.name = "On" + bone
		holder.bone_name = bone
		skeleton.add_child(holder)
		_attachments[bone] = holder
	holder.add_child(node)
	node.transform = skeleton.get_bone_global_rest(idx).affine_inverse() * model_transform


func _add_accessories() -> void:
	var head := skeleton.get_bone_global_rest(skeleton.find_bone("Head")).origin
	var chest := skeleton.get_bone_global_rest(skeleton.find_bone("UpperChest")).origin
	var neck := skeleton.get_bone_global_rest(skeleton.find_bone("Neck")).origin
	if look.get("hat") != null:
		var hat := Node3D.new()
		hat.name = "Hat"
		var brim := _mesh(_cylinder(0.22, 0.22, 0.022, 16), look.hat)
		var crown := _mesh(_cylinder(0.13, 0.15, 0.13, 14), look.hat)
		crown.position.y = 0.075
		var band := _mesh(_cylinder(0.151, 0.151, 0.03, 14), (look.hat as Color).darkened(0.45))
		band.position.y = 0.025
		hat.add_child(brim)
		hat.add_child(crown)
		hat.add_child(band)
		attach("Head", hat, Transform3D(Basis(Vector3.RIGHT, -0.08), head + Vector3(0, 0.185, -0.01)))
	if look.get("scarf") != null:
		var scarf := Node3D.new()
		scarf.name = "Scarf"
		var ring := MeshInstance3D.new()
		var torus := TorusMesh.new()
		torus.inner_radius = 0.06
		torus.outer_radius = 0.13
		torus.rings = 14
		torus.ring_segments = 8
		ring.mesh = torus
		ring.material_override = _flat(look.scarf)
		ring.scale = Vector3(1.0, 0.75, 0.95)
		scarf.add_child(ring)
		var tail := _mesh(_box(Vector3(0.09, 0.26, 0.025)), look.scarf)
		tail.position = Vector3(0.06, -0.15, 0.11)
		tail.rotation.z = 0.12
		scarf.add_child(tail)
		attach("Neck", scarf, Transform3D(Basis(Vector3.RIGHT, 0.18), neck + Vector3(0, 0.02, 0.0)))
	if look.get("backpack", false):
		var pack := Node3D.new()
		pack.name = "Backpack"
		var leather := Color(0.45, 0.31, 0.2)
		var main := _mesh(_box(Vector3(0.3, 0.38, 0.15)), leather)
		pack.add_child(main)
		var pocket := _mesh(_box(Vector3(0.2, 0.14, 0.05)), leather.darkened(0.15))
		pocket.position = Vector3(0, -0.08, -0.095)
		pack.add_child(pocket)
		var flap := _mesh(_box(Vector3(0.31, 0.12, 0.16)), leather.darkened(0.25))
		flap.position = Vector3(0, 0.16, -0.01)
		pack.add_child(flap)
		var tube := _mesh(_cylinder(0.045, 0.045, 0.5, 10), Color(0.62, 0.5, 0.34))
		tube.rotation.z = PI / 2.0
		tube.position = Vector3(0, 0.23, -0.02)
		pack.add_child(tube)
		for x in [-0.09, 0.09]:
			var strap := _mesh(_box(Vector3(0.035, 0.42, 0.02)), leather.darkened(0.35))
			strap.position = Vector3(x, 0.0, 0.2)
			pack.add_child(strap)
		attach("UpperChest", pack, Transform3D(Basis(), chest + Vector3(0, -0.06, -0.2)))


static func _mesh(mesh: Mesh, color: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = _flat(color)
	return mi


static func _flat(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.9
	return mat


static func _cylinder(bottom: float, top: float, height: float, sides: int) -> CylinderMesh:
	var m := CylinderMesh.new()
	m.bottom_radius = bottom
	m.top_radius = top
	m.height = height
	m.radial_segments = sides
	m.rings = 1
	return m


static func _box(size: Vector3) -> BoxMesh:
	var m := BoxMesh.new()
	m.size = size
	return m


# --- animacion --------------------------------------------------------------

func _build_animation() -> void:
	if _library == null:
		_library = load(LIBRARY_PATH)
	if _clips == null:
		_clips = CharacterClips.build(_library, skeleton)
	animation_player = AnimationPlayer.new()
	animation_player.name = "AnimationPlayer"
	_instance.add_child(animation_player)
	animation_player.root_node = animation_player.get_path_to(_instance)
	animation_player.add_animation_library("ual", _library)
	animation_player.add_animation_library("veralta", _clips)
	animation_tree = AnimationTree.new()
	animation_tree.name = "AnimationTree"
	_instance.add_child(animation_tree)
	animation_tree.root_node = animation_tree.get_path_to(_instance)
	animation_tree.anim_player = animation_tree.get_path_to(animation_player)
	animation_tree.tree_root = _tree()
	animation_tree.active = true
	poser = CharacterPoser.new()
	poser.name = "Poser"
	skeleton.add_child(poser)
	# La transicion empieza sin estado: se pide el del suelo.
	animation_tree.set("parameters/state/transition_request", STATE_NAMES[state])


func _tree() -> AnimationNodeBlendTree:
	var tree := AnimationNodeBlendTree.new()
	var loco := AnimationNodeBlendSpace1D.new()
	loco.min_space = 0.0
	loco.max_space = GAITS.size() - 1.0
	loco.sync = true
	for i in GAITS.size():
		loco.add_blend_point(_anim("ual/" + GAITS[i][0]), float(i), -1, StringName(GAITS[i][0]))
	tree.add_node("locomotion", loco, Vector2(0, 0))
	tree.add_node("ground_scale", AnimationNodeTimeScale.new(), Vector2(200, 0))
	tree.connect_node("ground_scale", 0, "locomotion")
	var swim := AnimationNodeBlendSpace1D.new()
	swim.min_space = 0.0
	swim.max_space = 1.0
	swim.add_blend_point(_anim("ual/Swim_Idle"), 0.0, -1, &"Swim_Idle")
	swim.add_blend_point(_anim("ual/Swim_Fwd"), 1.0, -1, &"Swim_Fwd")
	tree.add_node("swim", swim, Vector2(0, 150))
	tree.add_node("swim_scale", AnimationNodeTimeScale.new(), Vector2(200, 150))
	tree.connect_node("swim_scale", 0, "swim")
	var air := AnimationNodeBlendSpace1D.new()
	air.min_space = -1.0
	air.max_space = 1.0
	air.add_blend_point(_anim("veralta/Fall"), -1.0, -1, &"Fall")
	air.add_blend_point(_anim("veralta/Rise"), 1.0, -1, &"Rise")
	tree.add_node("air", air, Vector2(0, 300))
	tree.add_node("climb", _anim("veralta/Climb"), Vector2(0, 450))
	tree.add_node("climb_scale", AnimationNodeTimeScale.new(), Vector2(200, 450))
	tree.connect_node("climb_scale", 0, "climb")
	tree.add_node("glide", _anim("veralta/Glide"), Vector2(0, 600))
	tree.add_node("talk", _anim("ual/Idle_Talking"), Vector2(0, 750))
	tree.add_node("sit", _anim("ual/Sitting_Idle"), Vector2(0, 900))
	tree.add_node("work", _anim("ual/Fixing_Kneeling"), Vector2(0, 1050))
	tree.add_node("sit_talk", _anim("ual/Sitting_Talking"), Vector2(0, 1200))
	var transition := AnimationNodeTransition.new()
	transition.xfade_time = CROSSFADE
	for n in STATE_NAMES:
		transition.add_input(n)
	tree.add_node("state", transition, Vector2(450, 300))
	tree.connect_node("state", 0, "ground_scale")
	tree.connect_node("state", 1, "air")
	tree.connect_node("state", 2, "swim_scale")
	tree.connect_node("state", 3, "climb_scale")
	tree.connect_node("state", 4, "glide")
	tree.connect_node("state", 5, "talk")
	tree.connect_node("state", 6, "sit")
	tree.connect_node("state", 7, "work")
	tree.connect_node("state", 8, "sit_talk")
	var one_shot := AnimationNodeOneShot.new()
	one_shot.fadein_time = 0.1
	one_shot.fadeout_time = 0.18
	tree.add_node("action", one_shot, Vector2(700, 300))
	tree.add_node("action_anim", _anim("ual/Interact"), Vector2(450, 500))
	tree.connect_node("action", 0, "state")
	tree.connect_node("action", 1, "action_anim")
	tree.connect_node("output", 0, "action")
	return tree


static func _anim(anim_name: String) -> AnimationNodeAnimation:
	var node := AnimationNodeAnimation.new()
	node.animation = anim_name
	return node
