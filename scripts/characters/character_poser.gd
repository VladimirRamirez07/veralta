class_name CharacterPoser
extends SkeletonModifier3D
## Retoques encima de la animacion, despues del AnimationTree:
## - la columna se inclina hacia los lados al girar y hacia adelante al
##   acelerar, para que el cuerpo acompane el movimiento;
## - la cabeza (con algo de cuello) mira hacia un punto, con limites y
##   entrando y saliendo de a poco.
## Los angulos se aplican en el espacio del esqueleto, donde el personaje
## mira hacia +Z.

## Inclinacion lateral y hacia adelante, en radianes.
var lean_side: float = 0.0
var lean_forward: float = 0.0
## Punto del mundo al que mirar y que tanto (0 a 1).
var look_target: Vector3 = Vector3.ZERO
var look_weight: float = 0.0

const MAX_YAW: float = 1.15
const MAX_PITCH: float = 0.45
const NECK_SHARE: float = 0.4

var _spine: int = -1
var _chest: int = -1
var _neck: int = -1
var _head: int = -1


func _ready() -> void:
	var sk := get_skeleton()
	if sk:
		_spine = sk.find_bone("Spine")
		_chest = sk.find_bone("Chest")
		_neck = sk.find_bone("Neck")
		_head = sk.find_bone("Head")


func _process_modification() -> void:
	var sk := get_skeleton()
	if sk == null or _head < 0:
		return
	if absf(lean_side) > 0.001 or absf(lean_forward) > 0.001:
		var lean := Quaternion(Vector3.FORWARD, -lean_side * 0.5) * Quaternion(Vector3.RIGHT, lean_forward * 0.5)
		_rotate_bone(sk, _spine, lean)
		_rotate_bone(sk, _chest, lean)
	if look_weight > 0.001:
		var local_target := sk.global_transform.affine_inverse() * look_target
		var head_origin := sk.get_bone_global_pose(_head).origin
		var d := (local_target - head_origin)
		if d.length() < 0.05:
			return
		d = d.normalized()
		var yaw := clampf(atan2(d.x, d.z), -MAX_YAW, MAX_YAW)
		var pitch := clampf(asin(clampf(d.y, -1.0, 1.0)), -MAX_PITCH, MAX_PITCH)
		# Si el punto queda muy a la espalda, mejor no torcer la cabeza.
		var behind := 1.0 - smoothstep(1.9, 2.4, absf(atan2(d.x, d.z)))
		var w := look_weight * behind
		var turn := Quaternion(Vector3.UP, yaw * w) * Quaternion(Vector3.RIGHT, -pitch * w)
		_rotate_bone(sk, _neck, Quaternion.IDENTITY.slerp(turn, NECK_SHARE))
		_rotate_bone(sk, _head, Quaternion.IDENTITY.slerp(turn, 1.0 - NECK_SHARE))


## Gira un hueso con una rotacion dada en el espacio del esqueleto.
func _rotate_bone(sk: Skeleton3D, bone: int, rotation_in_skeleton: Quaternion) -> void:
	if bone < 0:
		return
	var parent := sk.get_bone_parent(bone)
	var parent_rot := sk.get_bone_global_pose(parent).basis.get_rotation_quaternion() if parent >= 0 else Quaternion.IDENTITY
	var local := sk.get_bone_pose_rotation(bone)
	var new_local := parent_rot.inverse() * rotation_in_skeleton * parent_rot * local
	sk.set_bone_pose_rotation(bone, new_local.normalized())
